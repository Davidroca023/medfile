import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/firebase_household_repository.dart';
import '../domain/household.dart';

final householdRepositoryProvider =
    Provider<HouseholdRepository>((ref) => FirebaseHouseholdRepository());

/// Núcleo del usuario actual: null = no tiene; loading mientras se consulta.
final householdIdProvider = StreamProvider<String?>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(null);
  return ref.watch(householdRepositoryProvider).watchHouseholdId(user.uid);
});

final personProvider = StreamProvider.family<PersonSummary?, String>(
  (ref, personId) => ref.watch(householdRepositoryProvider).watchPerson(personId),
);

final personAccessProvider = StreamProvider.family<List<AccessGrant>, String>(
  (ref, personId) => ref.watch(householdRepositoryProvider).watchAccess(personId),
);

final householdMembersProvider = StreamProvider<List<HouseholdMember>>((ref) {
  final hid = ref.watch(householdIdProvider).value;
  if (hid == null) return Stream.value(const []);
  return ref.watch(householdRepositoryProvider).watchMembers(hid);
});
