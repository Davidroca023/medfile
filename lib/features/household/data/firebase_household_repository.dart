import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/household.dart';

/// Lectura directa de Firestore; las escrituras pasan por Cloud Functions,
/// porque solo el servidor crea personas y consentimientos (arquitectura §6).
class FirebaseHouseholdRepository implements HouseholdRepository {
  FirebaseHouseholdRepository({FirebaseFirestore? firestore, FirebaseFunctions? functions})
      : _db = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  @override
  Stream<String?> watchHouseholdId(String uid) =>
      _db.doc('users/$uid').snapshots().map((snap) {
        final ids = (snap.data()?['householdIds'] as List?)?.cast<String>() ?? const [];
        return ids.isEmpty ? null : ids.first;
      });

  @override
  Stream<List<HouseholdMember>> watchMembers(String householdId) => _db
      .collection('households/$householdId/memberships')
      .snapshots()
      .map((snap) => snap.docs.map((d) {
            final data = d.data();
            return HouseholdMember(
              personId: d.id,
              displayName: (data['displayName'] as String?) ?? '',
              role: MemberRole.values.asNameMap()[data['role']] ?? MemberRole.dependent,
              uid: data['uid'] as String?,
              invited: data['status'] == 'invited',
            );
          }).toList()
            ..sort((a, b) => a.role.index != b.role.index
                ? a.role.index.compareTo(b.role.index)
                : a.displayName.compareTo(b.displayName)));

  /// Convierte "sin permiso" en null en vez de error.
  Stream<T?> _orNullIfDenied<T>(Stream<T?> source) => source.transform(
        StreamTransformer<T?, T?>.fromHandlers(handleError: (e, st, sink) {
          if (e is FirebaseException && e.code == 'permission-denied') {
            sink.add(null);
          } else {
            sink.addError(e, st);
          }
        }),
      );

  @override
  Stream<PersonSummary?> watchPerson(String personId) => _orNullIfDenied(
        _db.doc('persons/$personId').snapshots().map((snap) {
          final data = snap.data();
          if (data == null) return null;
          return PersonSummary(
            personId: snap.id,
            fullName: (data['fullName'] as String?) ?? '',
            birthDate: (data['birthDate'] as String?) ?? '',
          );
        }),
      );

  @override
  Stream<List<AccessGrant>> watchAccess(String personId) => _orNullIfDenied(
        _db
            .collection('persons/$personId/consents')
            .snapshots(includeMetadataChanges: true)
            // Sin conexión la caché puede estar vacía: eso no significa que nadie tenga acceso.
            .where((snap) => !(snap.metadata.isFromCache && snap.docs.isEmpty))
            .map((snap) => snap.docs.map((d) {
              final data = d.data();
              return AccessGrant(
                consentId: d.id,
                granteeUid: (data['grantee'] as Map?)?['id'] as String? ?? '',
                role: (data['role'] as String?) ?? 'viewer',
                basis: (data['basis'] as String?) ?? '',
                active: data['status'] == 'active',
                validUntil: (data['validUntil'] as Timestamp?)?.toDate(),
              );
            }).where((g) => g.active).toList()),
      ).map((list) => list ?? const []);

  Future<Object?> _call(String name, Map<String, Object> data) async {
    try {
      final result = await _functions.httpsCallable(name).call<Object?>(data);
      return result.data;
    } on FirebaseFunctionsException catch (e) {
      // Los mensajes del servidor ya están en español y no contienen datos médicos.
      throw HouseholdException(e.message ?? 'No se pudo completar la operación.');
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
  Future<int> acceptInvitations() async {
    final data = await _call('acceptInvitations', {});
    return (data is Map ? data['accepted'] as int? : null) ?? 0;
  }

  @override
  Future<void> revokeAccess({required String personId, required String consentId}) =>
      _call('revokeConsent', {'personId': personId, 'consentId': consentId});
}
