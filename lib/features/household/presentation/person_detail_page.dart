import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/presentation/auth_providers.dart';
import '../domain/household.dart';
import 'household_providers.dart';

/// Ficha de una persona: acceso a sus documentos y quién puede ver su historia.
class PersonDetailPage extends ConsumerWidget {
  const PersonDetailPage({super.key, required this.personId});

  final String personId;

  Future<void> _revoke(BuildContext context, WidgetRef ref, AccessGrant g, String who) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Quitar acceso?'),
        content: Text('$who dejará de ver esta historia clínica de inmediato.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Quitar acceso')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(householdRepositoryProvider).revokeAccess(personId: personId, consentId: g.consentId);
    } on HouseholdException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId));
    final access = ref.watch(personAccessProvider(personId));
    final members = ref.watch(householdMembersProvider).value ?? const [];
    final myUid = ref.watch(authStateProvider).value?.uid;
    final nameOf = {for (final m in members) if (m.uid != null) m.uid!: m.displayName};

    return Scaffold(
      appBar: AppBar(title: Text(person.value?.fullName ?? 'Persona')),
      body: person.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('No se pudo cargar la persona.')),
        data: (p) {
          if (p == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No tienes acceso a la historia clínica de esta persona.', textAlign: TextAlign.center),
              ),
            );
          }
          final grants = access.value ?? const <AccessGrant>[];
          return ListView(
            children: [
              ListTile(
                title: Text(p.fullName, style: Theme.of(context).textTheme.titleLarge),
                subtitle: Text('Fecha de nacimiento: ${p.birthDate}'),
              ),
              ListTile(
                leading: const Icon(Icons.folder_open),
                title: const Text('Documentos'),
                subtitle: const Text('Exámenes, imágenes, fórmulas y más'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/persona/$personId/documentos'),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text('Quién tiene acceso', style: Theme.of(context).textTheme.titleMedium),
              ),
              if (access.isLoading && !access.hasValue)
                const ListTile(
                  leading: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  subtitle: Text('Cargando accesos… Si tarda, revisa tu conexión a internet.'),
                )
              else if (grants.isEmpty)
                const ListTile(
                  subtitle: Text('Solo quien administra esta historia puede ver la lista de accesos.'),
                ),
              for (final g in grants)
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text(g.granteeUid == myUid ? 'Tú' : (nameOf[g.granteeUid] ?? 'Otra cuenta')),
                  subtitle: Text([
                    g.roleLabel,
                    if (g.validUntil != null)
                      'hasta ${g.validUntil!.day}/${g.validUntil!.month}/${g.validUntil!.year}',
                  ].join(' · ')),
                  trailing: g.revocable
                      ? TextButton(
                          onPressed: () => _revoke(context, ref, g,
                              g.granteeUid == myUid ? 'Tú' : (nameOf[g.granteeUid] ?? 'Esa cuenta')),
                          child: const Text('Quitar'),
                        )
                      : null,
                ),
            ],
          );
        },
      ),
    );
  }
}
