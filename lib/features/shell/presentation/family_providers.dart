import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ai/presentation/review_page.dart' show pendingProposalsProvider;
import '../../household/domain/household.dart';
import '../../household/presentation/household_providers.dart';

/// Una persona del núcleo cuya historia esta cuenta puede leer, con su color estable.
typedef ReadablePerson = ({int colorIndex, HouseholdMember member, PersonSummary person});

/// Historias que esta cuenta puede leer (Fase 4.4). Se basa en las mismas lecturas por persona
/// de siempre: si las reglas no dejan leer `persons/{pid}`, la persona no aparece.
final readablePersonsProvider = Provider.autoDispose<List<ReadablePerson>>((ref) {
  final members = ref.watch(householdMembersProvider).value ?? const <HouseholdMember>[];
  return [
    for (final (i, m) in members.indexed)
      if (ref.watch(personProvider(m.personId)).value case final p?) (colorIndex: i, member: m, person: p),
  ];
});

/// Total de propuestas pendientes en toda la familia, para el contador de la pestaña Por revisar.
final familyPendingCountProvider = Provider.autoDispose<int>((ref) {
  var total = 0;
  for (final r in ref.watch(readablePersonsProvider)) {
    total += ref.watch(pendingProposalsProvider(r.person.personId)).value?.length ?? 0;
  }
  return total;
});
