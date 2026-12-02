import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../household/presentation/household_providers.dart';
import '../data/lab_repository.dart';
import '../domain/lab.dart';

final labRepositoryProvider = Provider<LabRepository>((ref) => LabRepository());

final labSeriesProvider = StreamProvider.autoDispose.family<List<LabSeries>, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  return ref.watch(labRepositoryProvider).watch(personId).map(groupLabResults);
});
