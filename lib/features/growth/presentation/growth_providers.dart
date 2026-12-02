import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../household/presentation/household_providers.dart';
import '../data/firebase_growth_repository.dart';
import '../domain/growth.dart';

final growthRepositoryProvider = Provider<GrowthRepository>((ref) => FirebaseGrowthRepository());

final measurementsProvider = StreamProvider.autoDispose.family<List<Measurement>, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  return ref.watch(growthRepositoryProvider).watch(personId);
});

/// Tabla OMS de un indicador y sexo ('f' o 'm'), leída de assets/who/.
final whoTableProvider = FutureProvider.family<LmsTable, (GrowthIndicator, String)>((ref, key) async {
  final raw = await rootBundle.loadString('assets/who/${key.$1.asset}_${key.$2}.json');
  return LmsTable([
    for (final j in jsonDecode(raw) as List) LmsPoint.fromJson(j as Map<String, dynamic>),
  ]);
});
