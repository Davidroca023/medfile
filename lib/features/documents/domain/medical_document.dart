// Documento clínico (FHIR DocumentReference) y su contrato de repositorio.
import 'dart:typed_data';

import 'document_catalog.dart';

enum DocumentStatus { uploading, ready, error }

class DocumentFile {
  const DocumentFile({
    required this.storagePath,
    required this.mimeType,
    required this.sizeBytes,
    required this.sha256,
  });

  final String storagePath;
  final String mimeType;
  final int sizeBytes;
  final String sha256;

  bool get isPdf => mimeType == 'application/pdf';
}

class MedicalDocument {
  const MedicalDocument({
    required this.id,
    required this.personId,
    required this.title,
    required this.category,
    required this.examDate,
    required this.status,
    required this.files,
    this.subtype,
    this.institution,
    this.deletedAt,
    this.searchText = '',
    this.textPath,
  });

  final String id;
  final String personId;
  final String title;
  final String category;
  final String? subtype;
  final DateTime examDate;
  final String? institution;
  final DocumentStatus status;
  final List<DocumentFile> files;
  final DateTime? deletedAt;

  /// Texto del documento ya normalizado (Fase 3.1) para buscar por contenido.
  final String searchText;

  /// Ruta en Storage del texto completo (null = aún no se extrajo).
  final String? textPath;
  bool get hasText => textPath != null;

  DocumentCategory get categoryInfo => categoryById(category);
  bool get isDeleted => deletedAt != null;
}

/// Archivo elegido por el usuario, ya en memoria (nunca en la galería).
class PickedFile {
  const PickedFile({required this.bytes, required this.mimeType, required this.extension});

  final Uint8List bytes;
  final String mimeType;
  final String extension;
}

class NewDocument {
  const NewDocument({
    required this.title,
    required this.category,
    required this.examDate,
    this.subtype,
    this.institution,
  });

  final String title;
  final String category;
  final String? subtype;
  final DateTime examDate;
  final String? institution;
}

/// Tamaño máximo por archivo (arquitectura §7.1; las reglas de Storage lo exigen igual).
const maxFileBytes = 20 * 1024 * 1024;

abstract interface class DocumentRepository {
  /// Documentos de una persona, más recientes primero (incluye los de la papelera).
  Stream<List<MedicalDocument>> watchDocuments(String personId);

  /// Sube el documento y devuelve su id.
  Future<String> upload({required String personId, required NewDocument data, required PickedFile file});

  /// Extrae el texto (OCR en el teléfono para fotos; en el servidor para PDF). Sin IA.
  Future<void> extractText({required String personId, required String documentId, required PickedFile file});

  /// Texto completo ya extraído.
  Future<String> readText(String textPath);

  Future<Uint8List> download(DocumentFile file);

  Future<void> rename({required String personId, required String documentId, required String title});

  /// Borrado suave: va a la papelera y el servidor lo elimina a los 30 días.
  Future<void> moveToTrash({required String personId, required String documentId});

  Future<void> restore({required String personId, required String documentId});
}

class DocumentException implements Exception {
  const DocumentException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Filtro de la lista: categoría opcional y texto que busca en título, subtipo, institución
/// y en el contenido extraído del documento.
List<MedicalDocument> filterDocuments(
  List<MedicalDocument> docs, {
  String? category,
  String query = '',
  bool trash = false,
}) {
  final q = _fold(query.trim());
  return docs.where((d) {
    if (d.isDeleted != trash) return false;
    if (category != null && d.category != category) return false;
    if (q.isEmpty) return true;
    final haystack = '${_fold([d.title, d.subtype ?? '', d.institution ?? '', d.categoryInfo.label].join(' '))} ${d.searchText}';
    return haystack.contains(q);
  }).toList();
}

/// Minúsculas y sin tildes, para buscar "radiografia" y encontrar "Radiografía".
String _fold(String s) {
  const from = 'áéíóúüñÁÉÍÓÚÜÑ';
  const to = 'aeiouunaeiouun';
  final buf = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    buf.write(i >= 0 ? to[i] : ch);
  }
  return buf.toString();
}
