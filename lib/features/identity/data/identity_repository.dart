import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../ai/domain/ai_usage.dart';
import '../domain/admin_inbox.dart';
import '../domain/identity_check.dart';
import '../../../core/errors.dart';

/// Verificación de identidad (D25). Las fotos se suben directo a Storage (las reglas solo dejan
/// crear las tres de la propia cuenta); el resultado lo escribe siempre el servidor.
class IdentityRepository {
  IdentityRepository({FirebaseFirestore? firestore, FirebaseFunctions? functions, FirebaseStorage? storage})
    : _db = firestore ?? FirebaseFirestore.instance,
      _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1'),
      _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseStorage _storage;

  Future<Map<String, dynamic>> _call(String name, Map<String, Object?> data) async {
    try {
      final r = await _functions.httpsCallable(name).call<Object?>(data);
      return Map<String, dynamic>.from((r.data as Map?) ?? const {});
    } on FirebaseFunctionsException catch (e) {
      // Los mensajes del servidor están en español y no contienen datos personales.
      throw IdentityException(callableErrorMessage(e.code, e.message));
    }
  }

  Stream<IdentityCheck> watchMine(String uid) => _db.doc('identityChecks/$uid').snapshots().map((s) {
    final d = s.data();
    if (d == null) return IdentityCheck.none;
    return IdentityCheck(
      status: IdentityStatus.values.asNameMap()[d['status']] ?? IdentityStatus.none,
      level: (d['level'] as num?)?.toInt() ?? 1,
      rejectReason: d['rejectReason'] as String?,
      reviewedAt: (d['reviewedAt'] as Timestamp?)?.toDate(),
    );
  });

  Stream<bool> watchIsAdmin(String uid) =>
      _db.doc('admins/$uid').snapshots().map((s) => s.exists).handleError((_) => false);

  /// Sube las tres fotos (frente, reverso, selfie) y envía la solicitud.
  Future<void> submit({
    required String uid,
    required Uint8List front,
    required Uint8List back,
    required Uint8List selfie,
  }) async {
    final requestId = _db.collection('_').doc().id; // id aleatorio
    final base = 'identityChecks/$uid/$requestId';
    final meta = SettableMetadata(contentType: 'image/jpeg');
    try {
      await Future.wait([
        _storage.ref('$base/front.jpg').putData(front, meta),
        _storage.ref('$base/back.jpg').putData(back, meta),
        _storage.ref('$base/selfie.jpg').putData(selfie, meta),
      ]);
    } on FirebaseException catch (e) {
      throw IdentityException('No se pudieron subir las fotos (${e.code}). Revisa tu conexión.');
    }
    await _call('submitIdentityCheck', {'requestId': requestId});
  }

  // ---------- Administrador ----------

  Stream<List<PendingIdentityCheck>> watchPending() => _db
      .collection('identityChecks')
      .where('status', isEqualTo: 'pending')
      .orderBy('submittedAt')
      .snapshots()
      .map(
        (s) => s.docs.map((d) {
          final x = d.data();
          final id = (x['identifier'] as Map?) ?? const {};
          return PendingIdentityCheck(
            uid: d.id,
            requestId: (x['requestId'] as String?) ?? '',
            fullName: (x['fullName'] as String?) ?? '',
            idType: (id['type'] as String?) ?? '',
            idNumber: (id['number'] as String?) ?? '',
            submittedAt: (x['submittedAt'] as Timestamp?)?.toDate(),
          );
        }).toList(),
      );

  /// Bytes de una foto (solo el administrador puede leerlas). Se muestran en memoria, sin guardarlas.
  Future<Uint8List?> photo(PendingIdentityCheck c, String file) =>
      _storage.ref('identityChecks/${c.uid}/${c.requestId}/$file').getData(10 * 1024 * 1024);

  Future<void> review({required String uid, required bool approve, String? reason}) =>
      _call('reviewIdentityCheck', {'uid': uid, 'approve': approve, 'reason': ?reason});

  Stream<List<Organization>> watchOrganizations() => _db
      .collection('organizations')
      .snapshots()
      .map(
        (s) =>
            s.docs
                .map(
                  (d) => Organization(
                    id: d.id,
                    name: (d.data()['name'] as String?) ?? '',
                    nit: (d.data()['nit'] as String?) ?? '',
                    type: (d.data()['type'] as String?) ?? '',
                    status: (d.data()['status'] as String?) ?? 'pending',
                  ),
                )
                .toList()
              ..sort((a, b) => a.name.compareTo(b.name)),
      );

  Future<void> saveOrganization({required String name, required String nit, required String type}) =>
      _call('upsertOrganization', {'name': name, 'nit': nit, 'type': type});

  Future<void> setOrganizationStatus(String id, String status) =>
      _call('setOrganizationStatus', {'id': id, 'status': status});

  Stream<List<ApiClientInfo>> watchApiClients() => _db
      .collection('apiClients')
      .snapshots()
      .map(
        (s) =>
            s.docs
                .map(
                  (d) => ApiClientInfo(
                    id: d.id,
                    name: (d.data()['name'] as String?) ?? d.id,
                    nit: d.data()['nit'] as String?,
                    status: (d.data()['status'] as String?) ?? 'pending',
                  ),
                )
                .toList()
              ..sort((a, b) => a.name.compareTo(b.name)),
      );

  Future<void> setApiClientStatus(String clientId, String status) =>
      _call('setApiClientStatus', {'clientId': clientId, 'status': status});

  /// Uso de IA por familia y día de los últimos [days] días (Fase 6.4). Solo administradores.
  Stream<List<AiUsageDay>> watchAiUsage({int days = 30, DateTime? now}) {
    final since = colombiaDay((now ?? DateTime.now()).subtract(Duration(days: days - 1)));
    num n(Object? v) => v is num ? v : 0;
    return _db
        .collection('aiUsageDaily')
        .where('date', isGreaterThanOrEqualTo: since)
        .orderBy('date', descending: true)
        .limit(2000)
        .snapshots()
        .map(
          (s) => [
            for (final d in s.docs)
              AiUsageDay(
                householdId: (d.data()['householdId'] as String?) ?? '',
                date: (d.data()['date'] as String?) ?? '',
                calls: n(d.data()['calls']).toInt(),
                errors: n(d.data()['errors']).toInt(),
                inputTokens: n(d.data()['inputTokens']).toInt(),
                outputTokens: n(d.data()['outputTokens']).toInt(),
                costUsd: n(d.data()['costUsd']).toDouble(),
                unpricedCalls: n(d.data()['unpricedCalls']).toInt(),
              ),
          ],
        );
  }

  /// Registro de acciones del administrador, lo más reciente primero (Fase 5.3).
  Stream<List<AdminActionEntry>> watchAdminActions({int limit = 100}) => _db
      .collection('adminActions')
      .orderBy('at', descending: true)
      .limit(limit)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            AdminActionEntry(
              id: d.id,
              actorUid: (d.data()['actorUid'] as String?) ?? '',
              action: (d.data()['action'] as String?) ?? '',
              targetType: (d.data()['targetType'] as String?) ?? '',
              targetId: (d.data()['targetId'] as String?) ?? '',
              result: d.data()['result'] as String?,
              at: (d.data()['at'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0),
            ),
        ],
      );
}
