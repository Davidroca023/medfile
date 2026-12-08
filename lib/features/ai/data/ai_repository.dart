import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../../core/errors.dart';

/// Lectura de documentos con IA (Fase 3.2). La IA es opcional por núcleo y está
/// apagada por defecto; ver docs/cumplimiento-ia-y-datos.md.
class AiRepository {
  AiRepository({FirebaseFirestore? firestore, FirebaseFunctions? functions})
      : _db = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  Stream<bool> watchEnabled(String householdId) =>
      _db.doc('households/$householdId').snapshots().map((s) => s.data()?['aiEnabled'] == true);

  Future<Object?> _call(String name, Map<String, Object?> data) async {
    try {
      return (await _functions
              .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(minutes: 5)))
              .call<Object?>(data))
          .data;
    } on FirebaseFunctionsException catch (e) {
      throw AiException(callableErrorMessage(e.code, e.message));
    }
  }

  Future<void> setEnabled(String householdId, bool enabled) =>
      _call('setAiEnabled', {'householdId': householdId, 'enabled': enabled});

  /// Envía el texto (seudonimizado en el servidor) a la IA y devuelve cuántas propuestas quedaron por revisar.
  Future<int> extract({required String personId, required String documentId, bool allowSensitive = false}) async {
    final data = await _call('extractDocument', {
      'personId': personId,
      'documentId': documentId,
      'allowSensitive': allowSensitive,
    });
    return (data is Map ? (data['proposals'] as num?)?.toInt() : null) ?? 0;
  }
}

class AiException implements Exception {
  const AiException(this.message);
  final String message;
  @override
  String toString() => message;
}
