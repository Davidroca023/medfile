import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../domain/symptom.dart';
import '../../../core/errors.dart';

/// persons/{pid}/symptoms/{id} y el audio en Storage persons/{pid}/symptoms/{id}/audio.m4a
class FirebaseSymptomRepository implements SymptomRepository {
  FirebaseSymptomRepository({FirebaseFirestore? firestore, FirebaseStorage? storage, FirebaseAuth? auth})
      : _db = firestore ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> _col(String pid) => _db.collection('persons/$pid/symptoms');

  @override
  Stream<List<Symptom>> watch(String personId) => _col(personId).snapshots().map((s) {
        final list = [
          for (final d in s.docs)
            if (d.data()['onset'] is Timestamp)
              Symptom(
                id: d.id,
                description: (d.data()['description'] as String?) ?? '',
                severity: Severity.fromStored(d.data()['severity']),
                onset: (d.data()['onset'] as Timestamp).toDate(),
                endDate: (d.data()['endDate'] as Timestamp?)?.toDate(),
                audioPath: d.data()['audioPath'] as String?,
                audioSeconds: (d.data()['audioSeconds'] as num?)?.toInt(),
              ),
        ]..sort((a, b) => b.onset.compareTo(a.onset));
        return list;
      });

  @override
  Future<void> add(String personId, NewSymptom s) async {
    final error = validateSymptom(s);
    if (error != null) throw SymptomException(error);
    final ref = _col(personId).doc();
    String? audioPath;
    try {
      if (s.audio != null) {
        audioPath = 'persons/$personId/symptoms/${ref.id}/audio.m4a';
        await _storage.ref(audioPath).putData(s.audio!, SettableMetadata(contentType: 'audio/mp4'));
      }
      await ref.set({
        'description': s.description.trim(),
        'severity': s.severity.name,
        'onset': Timestamp.fromDate(s.onset),
        'endDate': s.endDate == null ? null : Timestamp.fromDate(s.endDate!),
        'audioPath': audioPath,
        'audioSeconds': s.audioSeconds,
        'createdBy': _auth.currentUser?.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw SymptomException(dataErrorMessage(e.code,
          permission: 'No tienes permiso para registrar síntomas de esta persona.',
          fallback: 'No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.'));
    }
  }

  @override
  Future<void> markEnded(String personId, String id, DateTime end) async {
    try {
      await _col(personId).doc(id).update({'endDate': Timestamp.fromDate(end)});
    } on FirebaseException catch (e) {
      throw SymptomException(dataErrorMessage(e.code, fallback: 'No se pudo guardar el cambio.'));
    }
  }

  @override
  Future<void> delete(String personId, Symptom s) async {
    try {
      await _col(personId).doc(s.id).delete();
      // La nota de voz la borra el servidor (función onSymptomDeleted).
    } on FirebaseException catch (e) {
      throw SymptomException(dataErrorMessage(e.code, fallback: 'No se pudo eliminar el síntoma.'));
    }
  }

  @override
  Future<Uint8List> downloadAudio(String path) async {
    try {
      final bytes = await _storage.ref(path).getData(5 * 1024 * 1024);
      if (bytes == null) throw const SymptomException('La nota de voz está vacía.');
      return bytes;
    } on FirebaseException catch (e) {
      throw SymptomException(dataErrorMessage(e.code, fallback: 'No se pudo reproducir la nota de voz.'));
    }
  }
}
