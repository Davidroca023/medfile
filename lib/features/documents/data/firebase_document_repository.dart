import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../domain/document_catalog.dart';
import '../domain/medical_document.dart';

/// Documentos en Firestore (persons/{pid}/documents) y archivos en Storage
/// (persons/{pid}/documents/{docId}/{fileId}.{ext}), según la arquitectura §5 y §7.1.
class FirebaseDocumentRepository implements DocumentRepository {
  FirebaseDocumentRepository({FirebaseFirestore? firestore, FirebaseStorage? storage, FirebaseAuth? auth})
      : _db = firestore ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> _docs(String personId) =>
      _db.collection('persons/$personId/documents');

  static MedicalDocument _map(String personId, DocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data() ?? const {};
    final files = ((data['files'] as List?) ?? const []).cast<Map>().map((f) => DocumentFile(
          storagePath: f['storagePath'] as String,
          mimeType: f['mimeType'] as String,
          sizeBytes: (f['sizeBytes'] as num).toInt(),
          sha256: (f['sha256'] as String?) ?? '',
        ));
    return MedicalDocument(
      id: d.id,
      personId: personId,
      title: (data['title'] as String?) ?? '',
      category: (data['category'] as String?) ?? 'otro',
      subtype: data['subtype'] as String?,
      institution: data['institution'] as String?,
      examDate: (data['examDate'] as Timestamp?)?.toDate() ?? DateTime(1970),
      status: DocumentStatus.values.asNameMap()[data['status']] ?? DocumentStatus.error,
      files: files.toList(),
      deletedAt: (data['deletedAt'] as Timestamp?)?.toDate(),
    );
  }

  @override
  Stream<List<MedicalDocument>> watchDocuments(String personId) => _docs(personId)
      .orderBy('examDate', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => _map(personId, d)).toList());

  @override
  Future<void> upload({required String personId, required NewDocument data, required PickedFile file}) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const DocumentException('Tu sesión se cerró. Vuelve a iniciar sesión.');
    if (file.bytes.lengthInBytes > maxFileBytes) {
      throw const DocumentException('El archivo supera el máximo de 20 MB.');
    }

    // 1) Documento en estado "subiendo" (flujo §7.1).
    final ref = _docs(personId).doc();
    final now = FieldValue.serverTimestamp();
    try {
      await ref.set({
        'title': data.title.trim(),
        'category': data.category,
        'subtype': data.subtype,
        'examDate': Timestamp.fromDate(data.examDate),
        'institution': (data.institution?.trim().isEmpty ?? true) ? null : data.institution!.trim(),
        'files': <Object>[],
        'status': DocumentStatus.uploading.name,
        'sensitivity': categoryById(data.category).sensitivity.name,
        'processing': {'status': 'none'},
        'createdBy': uid,
        'createdAt': now,
        'updatedAt': now,
      });

      // 2) Archivo en Storage.
      final fileId = _db.collection('_').doc().id;
      final path = 'persons/$personId/documents/${ref.id}/$fileId.${file.extension}';
      try {
        await _storage.ref(path).putData(file.bytes, SettableMetadata(contentType: file.mimeType));
      } on FirebaseException catch (e) {
        await ref.update({'status': DocumentStatus.error.name}).catchError((_) {});
        throw DocumentException(e.code == 'unauthorized'
            ? 'Storage rechazó el archivo (permiso del servidor). Avísale al administrador.'
            : 'No se pudo subir el archivo. Revisa tu conexión e inténtalo de nuevo.');
      }

      // 3) Listo: la lista se actualiza en tiempo real.
      await ref.update({
        'files': [
          {
            'storagePath': path,
            'mimeType': file.mimeType,
            'sizeBytes': file.bytes.lengthInBytes,
            'sha256': sha256.convert(file.bytes).toString(),
          }
        ],
        'status': DocumentStatus.ready.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      await ref.update({'status': DocumentStatus.error.name}).catchError((_) {});
      throw DocumentException(e.code == 'permission-denied' || e.code == 'unauthorized'
          ? 'No tienes permiso para agregar documentos a esta persona.'
          : 'No se pudo subir el documento. Revisa tu conexión e inténtalo de nuevo.');
    }
  }

  @override
  Future<Uint8List> download(DocumentFile file) async {
    try {
      final bytes = await _storage.ref(file.storagePath).getData(maxFileBytes);
      if (bytes == null) throw const DocumentException('El archivo está vacío.');
      return bytes;
    } on FirebaseException {
      throw const DocumentException('No se pudo abrir el archivo.');
    }
  }

  Future<void> _update(String personId, String documentId, Map<String, Object?> data) async {
    try {
      await _docs(personId).doc(documentId).update({...data, 'updatedAt': FieldValue.serverTimestamp()});
    } on FirebaseException {
      throw const DocumentException('No se pudo guardar el cambio.');
    }
  }

  @override
  Future<void> rename({required String personId, required String documentId, required String title}) {
    final t = title.trim();
    if (t.isEmpty || t.length > 120) {
      throw const DocumentException('El título debe tener entre 1 y 120 caracteres.');
    }
    return _update(personId, documentId, {'title': t});
  }

  @override
  Future<void> moveToTrash({required String personId, required String documentId}) =>
      _update(personId, documentId, {'deletedAt': FieldValue.serverTimestamp()});

  @override
  Future<void> restore({required String personId, required String documentId}) =>
      _update(personId, documentId, {'deletedAt': null});
}
