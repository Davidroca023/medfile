import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/firebase_household_repository.dart';
import '../domain/household.dart';

final householdRepositoryProvider =
    Provider<HouseholdRepository>((ref) => FirebaseHouseholdRepository());

/// uid de la sesión actual. Todo lo que lee datos depende de él: al cambiar de
/// cuenta se descartan las suscripciones anteriores (que el servidor ya cerró por permisos).
final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider.select((s) => s.value?.uid)),
);

/// Núcleo del usuario actual: null = no tiene; loading mientras se consulta.
final householdIdProvider = StreamProvider<String?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(householdRepositoryProvider).watchHouseholdId(uid);
});

final personProvider = StreamProvider.autoDispose.family<PersonSummary?, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(null);
  return ref.watch(householdRepositoryProvider).watchPerson(personId);
});

final personAccessProvider = StreamProvider.autoDispose.family<List<AccessGrant>, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  final canManage = ref.watch(personProvider(personId).select((p) => p.value?.canManage));
  if (canManage == null) return const Stream.empty(); // todavía cargando o sin acceso
  return ref.watch(householdRepositoryProvider).watchAccess(personId, onlyMine: !canManage);
});

final householdMembersProvider = StreamProvider<List<HouseholdMember>>((ref) {
  ref.watch(currentUidProvider);
  final hid = ref.watch(householdIdProvider).value;
  if (hid == null) return Stream.value(const []);
  return ref.watch(householdRepositoryProvider).watchMembers(hid);
});

/// Avisos de mayoría de edad del núcleo (D18).
final householdNoticesProvider = StreamProvider.autoDispose<List<HouseholdNotice>>((ref) {
  ref.watch(currentUidProvider);
  final hid = ref.watch(householdIdProvider).value;
  if (hid == null) return Stream.value(const []);
  return ref.watch(householdRepositoryProvider).watchNotices(hid);
});

/// Invitación pendiente más reciente de cada persona del núcleo (Fase 2.1), por personId.
final pendingInvitationsProvider = StreamProvider.autoDispose<Map<String, HouseholdInvitation>>((ref) {
  ref.watch(currentUidProvider);
  final hid = ref.watch(householdIdProvider).value;
  if (hid == null) return Stream.value(const {});
  return ref.watch(householdRepositoryProvider).watchInvitations(hid).map((list) {
    final byPerson = <String, HouseholdInvitation>{};
    for (final inv in list.where((i) => i.pending)) {
      final prev = byPerson[inv.personId];
      if (prev == null || inv.expiresAt.isAfter(prev.expiresAt)) byPerson[inv.personId] = inv;
    }
    return byPerson;
  });
});
