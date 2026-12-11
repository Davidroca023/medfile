import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/clinical_record.dart';
import '../../../core/errors.dart';

/// persons/{pid}/{allergies|medications|conditions|immunizations}/{id}
class FirebaseClinicalRepository implements ClinicalRepository {
  FirebaseClinicalRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> _col(String pid, RecordType t) =>
      _db.collection('persons/$pid/${t.collection}');

  @override
  Stream<List<ClinicalRecord>> watch(String personId, RecordType type) =>
      _col(personId, type).snapshots().map((s) {
        final list = s.docs.map((d) {
          final data = d.data();
          final values = <String, Object?>{};
          for (final f in type.fields) {
            final v = data[f.key];
            values[f.key] = v is Timestamp ? v.toDate() : v;
          }
          return ClinicalRecord(
            id: d.id,
            type: type,
            values: values,
            sourceDocId: data['sourceDocId'] as String?,
          );
        }).toList()
          // Más recientes primero; sin fecha, al final.
          ..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
        return list;
      });

  @override
  Future<String> save(String personId, RecordType type, Map<String, Object?> values,
      {String? id, String? sourceDocId}) async {
    final error = validateRecord(type, values);
    if (error != null) throw ClinicalException(error);

    final data = <String, Object?>{
      for (final f in type.fields)
        f.key: switch (values[f.key]) {
          final DateTime d => Timestamp.fromDate(d),
          final String s => s.trim().isEmpty ? null : s.trim(),
          final other => other,
        },
      'sourceDocId': sourceDocId,
      // Ingresado por la familia: se considera verificado (la IA de la Fase 3 creará no verificados).
      'verified': true,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    try {
      if (id == null) {
        final ref = await _col(personId, type).add({
          ...data,
          'createdBy': _auth.currentUser?.uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
        return ref.id;
      }
      await _col(personId, type).doc(id).update(data);
      return id;
    } on FirebaseException catch (e) {
      throw ClinicalException(dataErrorMessage(e.code,
          permission: 'No tienes permiso para modificar los registros de esta persona.',
          fallback: 'No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.'));
    }
  }

  @override
  Future<void> delete(String personId, RecordType type, String id) async {
    try {
      await _col(personId, type).doc(id).delete();
    } on FirebaseException catch (e) {
      throw ClinicalException(dataErrorMessage(e.code, fallback: 'No se pudo eliminar el registro.'));
    }
  }
}
