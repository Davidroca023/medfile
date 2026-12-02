import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/lab.dart';

/// Resultados de laboratorio en persons/{pid}/observations con category == 'lab'.
class LabRepository {
  LabRepository({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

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
                ),
          ]);

  Future<void> delete(String personId, String id) => _col(personId).doc(id).delete();
}
