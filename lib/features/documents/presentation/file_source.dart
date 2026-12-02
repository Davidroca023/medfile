import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart' hide PickedFile;

import '../domain/medical_document.dart';

enum FileSource { camera, gallery, pdf }

/// Obtiene el archivo en memoria. Las fotos de la cámara nunca se guardan en la
/// galería (invariante 5) y el temporal que crea el sistema se borra enseguida.
Future<PickedFile?> pickDocumentFile(FileSource source) async {
  switch (source) {
    case FileSource.camera:
    case FileSource.gallery:
      final image = await ImagePicker().pickImage(
        source: source == FileSource.camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 80, // comprime antes de subir (§7.1)
        requestFullMetadata: false, // sin ubicación ni otros metadatos
      );
      if (image == null) return null;
      final bytes = await image.readAsBytes();
      if (source == FileSource.camera) {
        try {
          await File(image.path).delete();
        } catch (_) {}
      }
      final lower = image.name.toLowerCase();
      final isPng = lower.endsWith('.png');
      return PickedFile(
        bytes: bytes,
        mimeType: isPng ? 'image/png' : 'image/jpeg',
        extension: isPng ? 'png' : 'jpg',
      );
    case FileSource.pdf:
      final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
      if (file == null) return null;
      final size = await file.length();
      if (size != null && size > maxFileBytes) {
        throw const DocumentException('El PDF supera el máximo de 20 MB.');
      }
      return PickedFile(bytes: await file.readAsBytes(), mimeType: 'application/pdf', extension: 'pdf');
  }
}
