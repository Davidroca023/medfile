import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../household/presentation/household_providers.dart';
import '../data/identity_repository.dart';
import '../../ai/domain/ai_usage.dart';
import '../domain/admin_inbox.dart';
import '../domain/identity_check.dart';

final identityRepositoryProvider = Provider<IdentityRepository>((ref) => IdentityRepository());

/// Estado de verificación de la cuenta actual.
final myIdentityProvider = StreamProvider<IdentityCheck>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(IdentityCheck.none);
  return ref.watch(identityRepositoryProvider).watchMine(uid);
});

/// ¿La cuenta actual es administradora de MedFile? (documento admins/{uid}).
final isAdminProvider = StreamProvider<bool>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(false);
  return ref.watch(identityRepositoryProvider).watchIsAdmin(uid);
});

/// Ficha (persona) de la cuenta actual dentro del núcleo, o null.
final myPersonIdProvider = Provider<String?>((ref) {
  final uid = ref.watch(currentUidProvider);
  final members = ref.watch(householdMembersProvider).value ?? const [];
  for (final m in members) {
    if (m.uid != null && m.uid == uid) return m.personId;
  }
  return null;
});

final pendingChecksProvider = StreamProvider.autoDispose<List<PendingIdentityCheck>>(
  (ref) => ref.watch(identityRepositoryProvider).watchPending(),
);

final organizationsProvider = StreamProvider.autoDispose<List<Organization>>(
  (ref) => ref.watch(identityRepositoryProvider).watchOrganizations(),
);

final apiClientsProvider = StreamProvider.autoDispose<List<ApiClientInfo>>(
  (ref) => ref.watch(identityRepositoryProvider).watchApiClients(),
);

/// Registro de acciones del administrador (Fase 5.3).
final adminActionsProvider = StreamProvider.autoDispose<List<AdminActionEntry>>(
  (ref) => ref.watch(identityRepositoryProvider).watchAdminActions(),
);

/// Uso de IA de los últimos 30 días (Fase 6.4).
final aiUsageProvider = StreamProvider.autoDispose<List<AiUsageDay>>(
  (ref) => ref.watch(identityRepositoryProvider).watchAiUsage(),
);
