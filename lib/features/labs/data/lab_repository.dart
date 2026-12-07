import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/lab.dart';

/// Resultados de laboratorio en persons/{pid}/observations con category == 'lab'.
class LabRepository {
  LabRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> _col(String pid) => _db.collection('persons/$pid/observations');

  Stream<List<LabResult>> watch(String personId) =>
      _col(personId).where('category', isEqualTo: 'lab').snapshots().map((s) => [
            for (final d in s.docs)
              // Si el examen no traía fecha, se usa la fecha en que se confirmó.
              if (((d.data()['date'] ?? d.data()['createdAt']) as Timestamp?)?.toDate() case final date?)
                LabResult(
                  id: d.id,
                  name: (d.data()['name'] as String?) ?? 'Examen',
                  date: date,
                  value: (d.data()['value'] as num?)?.toDouble(),
                  valueText: d.data()['valueText'] as String?,
                  unit: d.data()['unit'] as String?,
                  refLow: (d.data()['refLow'] as num?)?.toDouble(),
                  refHigh: (d.data()['refHigh'] as num?)?.toDouble(),
                  refText: d.data()['refText'] as String?,
                  sourceDocId: d.data()['sourceDocId'] as String?,
                  manual: d.data()['source'] == 'manual',
                ),
          ]);

  Future<void> delete(String personId, String id) => _col(personId).doc(id).delete();

  /// Resultado escrito a mano (Fase 2.2): misma forma que los confirmados desde un documento
  /// (ProposalsRepository.acceptLabResult), sin documento de soporte y con source: 'manual'.
  Future<void> addManual(String personId, NewLabResult r) => _col(personId).add({
        'category': 'lab',
        'name': r.name,
        'code': r.name.trim().toLowerCase(),
        'value': r.value,
        'valueText': r.valueText,
        'unit': r.unit,
        'refLow': r.refLow,
        'refHigh': r.refHigh,
        'refText': null,
        'date': Timestamp.fromDate(r.date),
        'sourceDocId': null,
        'source': 'manual',
        'verified': true,
        'extractedBy': null,
        'createdBy': _auth.currentUser?.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
}
