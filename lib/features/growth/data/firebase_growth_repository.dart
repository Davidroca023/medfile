import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/growth.dart';
import '../../../core/errors.dart';

/// Medidas en persons/{pid}/observations (FHIR Observation): code, value, unit, date.
class FirebaseGrowthRepository implements GrowthRepository {
  FirebaseGrowthRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> _col(String pid) => _db.collection('persons/$pid/observations');

  @override
  Stream<List<Measurement>> watch(String personId) =>
      _col(personId).where('category', isEqualTo: 'growth').snapshots().map((s) {
        final list = <Measurement>[];
        for (final d in s.docs) {
          final data = d.data();
          final ind = GrowthIndicator.values.where((i) => i.asset == data['code']).firstOrNull;
          final value = (data['value'] as num?)?.toDouble();
          final date = (data['date'] as Timestamp?)?.toDate();
          if (ind == null || value == null || date == null) continue;
          list.add(Measurement(
              id: d.id, indicator: ind, value: value, date: date, sourceDocId: data['sourceDocId'] as String?));
        }
        list.sort((a, b) => a.date.compareTo(b.date));
        return list;
      });

  @override
  Future<void> add(String personId, DateTime date, Map<GrowthIndicator, double> values,
      {String? sourceDocId}) async {
    if (values.isEmpty) throw const GrowthException('Ingresa al menos una medida.');
    for (final e in values.entries) {
      final ok = switch (e.key) {
        GrowthIndicator.weight => e.value > 0.3 && e.value < 250,
        GrowthIndicator.height => e.value > 30 && e.value < 250,
        GrowthIndicator.head => e.value > 20 && e.value < 70,
        GrowthIndicator.bmi => true,
      };
      if (!ok) throw GrowthException('${e.key.label}: el valor ${e.value} ${e.key.unit} no parece válido.');
    }
    final batch = _db.batch();
    for (final e in values.entries) {
      batch.set(_col(personId).doc(), {
        'category': 'growth',
        'code': e.key.asset,
        'name': e.key.label,
        'value': e.value,
        'unit': e.key.unit,
        'date': Timestamp.fromDate(date),
        'sourceDocId': sourceDocId,
        'verified': true,
        'createdBy': _auth.currentUser?.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw GrowthException(dataErrorMessage(e.code,
          permission: 'No tienes permiso para registrar medidas de esta persona.',
          fallback: 'No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.'));
    }
  }

  @override
  Future<void> delete(String personId, String id) async {
    try {
      await _col(personId).doc(id).delete();
    } on FirebaseException catch (e) {
      throw GrowthException(dataErrorMessage(e.code, fallback: 'No se pudo eliminar la medida.'));
    }
  }
}
