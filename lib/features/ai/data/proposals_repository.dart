import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../integrations/domain/fhir_import.dart';
import '../domain/ai_proposal.dart';

/// persons/{pid}/aiProposals: lo que propuso la IA, pendiente de revisión.
class ProposalsRepository {
  ProposalsRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> _col(String pid) => _db.collection('persons/$pid/aiProposals');

  Stream<List<AiProposal>> watchPending(String personId) =>
      _col(personId).where('status', isEqualTo: 'pending').snapshots().map((s) => [
            for (final d in s.docs)
              if (ProposalType.values.asNameMap()[d.data()['type']] case final type?)
                AiProposal(
                  id: d.id,
                  type: type,
                  values: Map<String, Object?>.from((d.data()['values'] as Map?) ?? const {}),
                  documentId: (d.data()['documentId'] as String?) ?? '',
                  model: (d.data()['model'] as String?) ?? '',
                  source: (d.data()['source'] as String?) ?? 'ai',
                  sourceLabel: d.data()['sourceLabel'] as String?,
                ),
          ]);

  Future<void> reject(String personId, String id) => _col(personId).doc(id).update({
        'status': 'rejected',
        'reviewedBy': _auth.currentUser?.uid,
        'reviewedAt': FieldValue.serverTimestamp(),
      });

  Future<void> markAccepted(String personId, String id, String recordPath) => _col(personId).doc(id).update({
        'status': 'accepted',
        'recordPath': recordPath,
        'reviewedBy': _auth.currentUser?.uid,
        'reviewedAt': FieldValue.serverTimestamp(),
      });

  /// Archivo FHIR importado (D26): cada dato queda pendiente en "Por revisar". Devuelve cuántos.
  Future<int> addImported(String personId, FhirImportResult result, String fileName) async {
    final importId = _col(personId).doc().id;
    final batch = _db.batch();
    for (final item in result.items) {
      batch.set(_col(personId).doc(), {
        'type': item.type.name,
        'values': item.values,
        'status': 'pending',
        'source': 'fhir_import',
        'sourceLabel': fileName,
        'documentId': 'import:$importId',
        'model': '',
        'createdBy': _auth.currentUser?.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    return result.items.length;
  }

  /// Un resultado de laboratorio confirmado pasa a observations (FHIR Observation, categoría lab).
  Future<void> acceptLabResult(String personId, AiProposal p, {double? value, String? unit}) async {
    final v = p.values;
    final date = DateTime.tryParse((v['date'] ?? '').toString());
    final ref = _col(personId).parent!.collection('observations').doc();
    final batch = _db.batch();
    batch.set(ref, {
      'category': 'lab',
      'name': v['name'],
      'code': (v['name'] ?? '').toString().trim().toLowerCase(),
      'value': value ?? (v['value'] as num?)?.toDouble(),
      'valueText': v['valueText'],
      'unit': unit ?? v['unit'],
      'refLow': (v['refLow'] as num?)?.toDouble(),
      'refHigh': (v['refHigh'] as num?)?.toDouble(),
      'refText': v['refText'],
      'date': date == null ? null : Timestamp.fromDate(date),
      'sourceDocId': p.isImport ? null : p.documentId,
      'verified': true,
      'extractedBy': p.isImport ? 'fhir_import' : p.model,
      'createdBy': _auth.currentUser?.uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(_col(personId).doc(p.id), {
      'status': 'accepted',
      'recordPath': ref.path,
      'reviewedBy': _auth.currentUser?.uid,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}
