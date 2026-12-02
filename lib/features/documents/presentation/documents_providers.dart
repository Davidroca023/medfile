import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../household/presentation/household_providers.dart';
import '../data/firebase_document_repository.dart';
import '../domain/medical_document.dart';

final documentRepositoryProvider =
    Provider<DocumentRepository>((ref) => FirebaseDocumentRepository());

/// Se descarta al salir de la pantalla y al cambiar de cuenta.
final documentsProvider = StreamProvider.autoDispose.family<List<MedicalDocument>, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  return ref.watch(documentRepositoryProvider).watchDocuments(personId);
});
