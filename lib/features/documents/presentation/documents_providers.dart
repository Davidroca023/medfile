import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/firebase_document_repository.dart';
import '../domain/medical_document.dart';

final documentRepositoryProvider =
    Provider<DocumentRepository>((ref) => FirebaseDocumentRepository());

final documentsProvider = StreamProvider.family<List<MedicalDocument>, String>(
  (ref, personId) => ref.watch(documentRepositoryProvider).watchDocuments(personId),
);
