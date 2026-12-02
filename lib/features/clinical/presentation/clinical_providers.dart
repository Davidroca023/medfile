import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../household/presentation/household_providers.dart';
import '../data/firebase_clinical_repository.dart';
import '../domain/clinical_record.dart';

final clinicalRepositoryProvider =
    Provider<ClinicalRepository>((ref) => FirebaseClinicalRepository());

/// Registros de un tipo para una persona. Clave: (personId, tipo).
final clinicalRecordsProvider =
    StreamProvider.autoDispose.family<List<ClinicalRecord>, (String, RecordType)>((ref, key) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  return ref.watch(clinicalRepositoryProvider).watch(key.$1, key.$2);
});
