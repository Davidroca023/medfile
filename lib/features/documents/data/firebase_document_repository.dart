import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/document_catalog.dart';
import '../domain/medical_document.dart';
import '../../../core/errors.dart';

/// Documentos en Firestore (persons/{pid}/documents) y archivos en Storage
/// (persons/{pid}/documents/{docId}/{fileId}.{ext}), según la arquitectura §5 y §7.1.
class FirebaseDocumentRepository implements DocumentRepository {
  FirebaseDocumentRepository(
      {FirebaseFirestore? firestore, FirebaseStorage? storage, FirebaseAuth? auth, FirebaseFunctions? functions})
      : _db = firestore ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1');

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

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
      searchText: (data['searchText'] as String?) ?? '',
      textPath: ((data['processing'] as Map?)?['text'] as Map?)?['path'] as String?,
    );
  }

  @override
  Stream<List<MedicalDocument>> watchDocuments(String personId) => _docs(personId)
      .orderBy('examDate', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => _map(personId, d)).toList());

  @override
  Future<String> upload({required String personId, required NewDocument data, required PickedFile file}) async {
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
        throw DocumentException(dataErrorMessage(e.code,
            permission: 'Storage rechazó el archivo (permiso del servidor). Avísale al administrador.',
            fallback: 'No se pudo subir el archivo. Revisa tu conexión e inténtalo de nuevo.'));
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
      return ref.id;
    } on FirebaseException catch (e) {
      await ref.update({'status': DocumentStatus.error.name}).catchError((_) {});
      throw DocumentException(dataErrorMessage(e.code,
          permission: 'No tienes permiso para agregar documentos a esta persona.',
          fallback: 'No se pudo subir el documento. Revisa tu conexión e inténtalo de nuevo.'));
    }
  }

  @override
  Future<Uint8List> download(DocumentFile file) async {
    try {
      final bytes = await _storage.ref(file.storagePath).getData(maxFileBytes);
      if (bytes == null) throw const DocumentException('El archivo está vacío.');
      return bytes;
    } on FirebaseException catch (e) {
      throw DocumentException(dataErrorMessage(e.code, fallback: 'No se pudo abrir el archivo.'));
    }
  }

  Future<void> _update(String personId, String documentId, Map<String, Object?> data) async {
    try {
      await _docs(personId).doc(documentId).update({...data, 'updatedAt': FieldValue.serverTimestamp()});
    } on FirebaseException catch (e) {
      throw DocumentException(dataErrorMessage(e.code, fallback: 'No se pudo guardar el cambio.'));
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

  @override
  Future<void> extractText({required String personId, required String documentId, required PickedFile file}) async {
    try {
      if (file.mimeType == 'application/pdf') {
        // El PDF ya está en Storage: el servidor lee su capa de texto.
        await _functions
            .httpsCallable('extractPdfText')
            .call<Object?>({'personId': personId, 'documentId': documentId});
        return;
      }
      // Foto: OCR en el teléfono. La imagen no sale del dispositivo para esto.
      final dir = await getTemporaryDirectory();
      final tmp = File('${dir.path}/ocr_${DateTime.now().microsecondsSinceEpoch}.${file.extension}');
      await tmp.writeAsBytes(file.bytes, flush: true);
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        final result = await recognizer.processImage(InputImage.fromFilePath(tmp.path));
        await _functions.httpsCallable('saveDocumentText').call<Object?>({
          'personId': personId,
          'documentId': documentId,
          'text': result.text,
        });
      } finally {
        await recognizer.close();
        await tmp.delete().catchError((_) => tmp);
      }
    } on FirebaseFunctionsException catch (e) {
      throw DocumentException(callableErrorMessage(e.code, e.message, fallback: 'No se pudo extraer el texto.'));
    }
  }

  @override
  Future<String> readText(String textPath) async {
    try {
      final bytes = await _storage.ref(textPath).getData(2 * 1024 * 1024);
      final json = jsonDecode(utf8.decode(bytes ?? Uint8List(0))) as Map<String, dynamic>;
      return (json['text'] as String?) ?? '';
    } on FirebaseException catch (e) {
      throw DocumentException(dataErrorMessage(e.code, fallback: 'No se pudo leer el texto del documento.'));
    }
  }
}