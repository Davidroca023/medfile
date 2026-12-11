import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/household.dart';
import '../../../core/errors.dart';

/// Lectura directa de Firestore; las escrituras pasan por Cloud Functions,
/// porque solo el servidor crea personas y consentimientos (arquitectura §6).
class FirebaseHouseholdRepository implements HouseholdRepository {
  FirebaseHouseholdRepository({FirebaseFirestore? firestore, FirebaseFunctions? functions, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1'),
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;

  @override
  Stream<String?> watchHouseholdId(String uid) => _db.doc('users/$uid').snapshots().map((snap) {
    final ids = (snap.data()?['householdIds'] as List?)?.cast<String>() ?? const [];
    return ids.isEmpty ? null : ids.first;
  });

  @override
  Stream<List<HouseholdMember>> watchMembers(String householdId) => _db
      .collection('households/$householdId/memberships')
      .snapshots()
      .map(
        (snap) =>
            snap.docs.map((d) {
              final data = d.data();
              return HouseholdMember(
                personId: d.id,
                displayName: (data['displayName'] as String?) ?? '',
                role: MemberRole.values.asNameMap()[data['role']] ?? MemberRole.dependent,
                uid: data['uid'] as String?,
                invited: data['status'] == 'invited',
              );
            }).toList()..sort(
              (a, b) => a.role.index != b.role.index
                  ? a.role.index.compareTo(b.role.index)
                  : a.displayName.compareTo(b.displayName),
            ),
      );

  /// Convierte "sin permiso" en null en vez de error.
  Stream<T?> _orNullIfDenied<T>(Stream<T?> source) => source.transform(
    StreamTransformer<T?, T?>.fromHandlers(
      handleError: (e, st, sink) {
        if (e is FirebaseException && e.code == 'permission-denied') {
          sink.add(null);
        } else {
          sink.addError(e, st);
        }
      },
    ),
  );

  @override
  Stream<PersonSummary?> watchPerson(String personId) => _orNullIfDenied(
    _db.doc('persons/$personId').snapshots().map((snap) {
      final data = snap.data();
      if (data == null) return null;
      final mine = (data['acl'] as Map?)?[_auth.currentUser?.uid] as Map?;
      final exp = (mine?['exp'] as Timestamp?)?.toDate();
      return PersonSummary(
        personId: snap.id,
        fullName: (data['fullName'] as String?) ?? '',
        birthDate: (data['birthDate'] as String?) ?? '',
        sexAtBirth: (data['sexAtBirth'] as String?) ?? '',
        canManage:
            ((mine?['perms'] as List?) ?? const []).contains('manage') && (exp == null || exp.isAfter(DateTime.now())),
        canShare:
            ((mine?['perms'] as List?) ?? const []).contains('share') && (exp == null || exp.isAfter(DateTime.now())),
        canWrite:
            ((mine?['perms'] as List?) ?? const []).contains('write') && (exp == null || exp.isAfter(DateTime.now())),
        lifecycle: (data['lifecycle'] as String?) ?? 'independent',
        isMe: data['linkedUid'] != null && data['linkedUid'] == _auth.currentUser?.uid,
        parentsDecision: (data['comingOfAge'] as Map?)?['parentsDecision'] as String?,
        isCaregiver: mine?['role'] == 'caregiver',
        careStatus: (data['care'] as Map?)?['status'] as String?,
        careReviewDueAt: ((data['care'] as Map?)?['reviewDueAt'] as Timestamp?)?.toDate(),
        careEvidenceDocId: (data['care'] as Map?)?['evidenceDocId'] as String?,
        idDocument: IdDocument.fromJson(data['identifier']),
      );
    }),
  );

  @override
  Stream<List<AccessGrant>> watchAccess(String personId, {bool onlyMine = false}) {
    Query<Map<String, dynamic>> q = _db.collection('persons/$personId/consents');
    // Quien no administra la historia solo puede ver su propio acceso (reglas de Firestore).
    if (onlyMine) q = q.where('grantee.id', isEqualTo: _auth.currentUser?.uid);
    return q
        .snapshots(includeMetadataChanges: true)
        // Sin conexión la caché puede estar vacía: eso no significa que nadie tenga acceso.
        .where((snap) => !(snap.metadata.isFromCache && snap.docs.isEmpty))
        // Los accesos de software (D23) se muestran aparte, en "Software conectado".
        .map(
          (snap) => snap.docs
              .where((d) => (d.data()['grantee'] as Map?)?['type'] != 'client')
              .map((d) {
                final data = d.data();
                return AccessGrant(
                  consentId: d.id,
                  granteeUid: (data['grantee'] as Map?)?['id'] as String? ?? '',
                  role: (data['role'] as String?) ?? 'viewer',
                  basis: (data['basis'] as String?) ?? '',
                  active: data['status'] == 'active',
                  validUntil: (data['validUntil'] as Timestamp?)?.toDate(),
                  verificationLevel: ((data['verification'] as Map?)?['level'] as num?)?.toInt() ?? 0,
                );
              })
              .where((g) => g.active)
              .toList(),
        );
  }

  Future<Object?> _call(String name, Map<String, Object> data) async {
    try {
      final result = await _functions.httpsCallable(name).call<Object?>(data);
      return result.data;
    } on FirebaseFunctionsException catch (e) {
      // Los mensajes del servidor ya están en español y no contienen datos médicos.
      throw HouseholdException(callableErrorMessage(e.code, e.message));
    }
  }

  @override
  Future<void> createHousehold({required String name, required PersonInput self}) =>
      _call('createHousehold', {'name': name.trim(), 'self': self.toJson()});

  @override
  Future<void> addDependent({required String householdId, required PersonInput person}) =>
      _call('createPerson', {'householdId': householdId, 'person': person.toJson()});

  @override
  Future<void> inviteSpouse({required String householdId, required String email, required PersonInput spouse}) =>
      _call('inviteSpouse', {'householdId': householdId, 'email': email.trim(), 'spouse': spouse.toJson()});

  @override
  Stream<List<HouseholdInvitation>> watchInvitations(String householdId) =>
      _db.collection('households/$householdId/invitations').snapshots().map(
        (snap) => snap.docs
            .map((d) {
              final data = d.data();
              final expiresAt = (data['expiresAt'] as Timestamp?)?.toDate();
              final personId = data['personId'] as String?;
              if (expiresAt == null || personId == null) return null;
              return HouseholdInvitation(
                id: d.id,
                personId: personId,
                status: (data['status'] as String?) ?? '',
                expiresAt: expiresAt,
                emailStatus: data['emailStatus'] as String?,
                emailSentAt: (data['emailSentAt'] as Timestamp?)?.toDate(),
              );
            })
            .whereType<HouseholdInvitation>()
            .toList(),
      );

  @override
  Future<bool> resendInvitation({required String householdId, required String invitationId}) async {
    final data = await _call('resendInvitation', {'householdId': householdId, 'invitationId': invitationId});
    return data is Map && data['emailStatus'] == 'sent';
  }

  @override
  Future<int> acceptInvitations() async {
    final data = await _call('acceptInvitations', {});
    return (data is Map ? data['accepted'] as int? : null) ?? 0;
  }

  @override
  Future<void> grantAccess({required String personId, required String granteeUid, bool asCaregiver = false}) =>
      _call('grantAccess', {'personId': personId, 'granteeUid': granteeUid, if (asCaregiver) 'role': 'caregiver'});

  // El documento lo escribe la app directamente: las reglas validan tipo y número (D25).
  @override
  Future<void> setIdDocument({required String personId, IdDocument? document}) =>
      _db.doc('persons/$personId').update({'identifier': document?.toJson()});

  @override
  Future<String> createCaredAdult({
    required String householdId,
    required PersonInput person,
    required String basis,
  }) async {
    final data = await _call('createCaredAdult', {
      'householdId': householdId,
      'person': person.toJson(),
      'basis': basis,
    });
    return (data as Map)['personId'] as String;
  }

  @override
  Future<void> confirmCareEvidence({required String personId, required String documentId}) =>
      _call('confirmCareEvidence', {'personId': personId, 'documentId': documentId});

  @override
  Future<String?> confirmCareReview({required String personId}) async {
    final data = await _call('confirmCareReview', {'personId': personId});
    return data is Map ? data['reviewDueAt'] as String? : null;
  }

  @override
  Future<void> revokeAccess({required String personId, required String consentId}) =>
      _call('revokeConsent', {'personId': personId, 'consentId': consentId});

  @override
  Future<void> inviteToOwnHistory({required String personId, required String email}) =>
      _call('inviteToOwnHistory', {'personId': personId, 'email': email.trim()});

  @override
  Future<String?> setParentsAccess({required String personId, required bool keep}) async {
    final data = await _call('setParentsAccess', {'personId': personId, 'keep': keep});
    return data is Map ? data['minorUntil'] as String? : null;
  }

  @override
  Stream<List<HouseholdNotice>> watchNotices(String householdId) =>
      _db.collection('households/$householdId/notices').snapshots().map((s) {
        final latest = <String, HouseholdNotice>{};
        for (final d in s.docs) {
          final data = d.data();
          final pid = data['personId'] as String?;
          final type = data['type'] as String?;
          final at = ((data['adultAt'] ?? data['reviewDueAt']) as Timestamp?)?.toDate();
          final milestone = (data['milestone'] as num?)?.toInt();
          if (!{'coming_of_age', 'care_review'}.contains(type) || pid == null || at == null || milestone == null) {
            continue;
          }
          final key = '$type/$pid';
          final prev = latest[key];
          // El aviso más reciente: el de menor hito, y para la revisión, la fecha más nueva.
          if (prev == null || at.isAfter(prev.adultAt) || (at == prev.adultAt && milestone < prev.milestone)) {
            latest[key] = HouseholdNotice(type: type!, personId: pid, milestone: milestone, adultAt: at);
          }
        }
        return latest.values.toList();
      });
}
