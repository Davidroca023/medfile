import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/app_info.dart';
import '../../../core/design/gallery_page.dart';
import '../../../core/flavor.dart';
import '../../../core/router.dart';
import '../../ai/presentation/ai_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../household/domain/household.dart';
import '../../household/presentation/care_widgets.dart';
import '../../household/presentation/coming_of_age_widgets.dart';
import '../../household/presentation/household_providers.dart';
import '../../household/presentation/invitation_widgets.dart';
import '../../identity/presentation/identity_providers.dart';
import '../../notifications/push_service.dart';
import '../../shell/presentation/profile_menu.dart';
import 'home_panel.dart';
import '../../shell/presentation/shell_providers.dart';
import '../../../core/design/components/async_view.dart';
import '../../../core/design/components/person_avatar.dart';

/// Inicio: personas del núcleo familiar.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Diseño MyHealth (Fase 4.2): Inicio como panel. Esta pantalla queda como diseño anterior (dev).
    if (!ref.watch(legacyDesignProvider)) return const HomePanel();
    final info = ref.watch(appInfoProvider);
    final members = ref.watch(householdMembersProvider);
    final invitations = ref.watch(pendingInvitationsProvider).value ?? const {};
    ref.watch(aiEnabledProvider); // mantiene actualizado el menú de opciones
    final isAdmin = ref.watch(isAdminProvider).value ?? false;
    ref.watch(pushRegistrationProvider); // registra este teléfono para avisos (D20)
    final legacy = ref.watch(legacyDesignProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(info.flavor.appTitle),
        // Diseño MyHealth (Fase 4.1): menú de perfil. El diseño anterior conserva el menú ⋮.
        actions: !legacy
            ? const [ProfileMenuButton(), SizedBox(width: 8)]
            : [
          PopupMenuButton<String>(
            tooltip: 'Opciones',
            onSelected: (v) {
              if (v == 'ai') toggleAi(context, ref, !(ref.read(aiEnabledProvider).value ?? false));
              if (v == 'identity') context.push(Routes.verifyIdentity);
              if (v == 'account') context.push(Routes.account);
              if (v == 'admin') context.push(Routes.admin);
              if (v == 'gallery') context.push(DesignGalleryPage.route);
              if (v == 'modern') ref.read(legacyDesignProvider.notifier).set(false);
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: 'ai',
                checked: ref.read(aiEnabledProvider).value ?? false,
                child: const Text('Lectura de documentos con IA'),
              ),
              const PopupMenuItem(value: 'identity', child: Text('Verificar mi identidad')),
              const PopupMenuItem(value: 'account', child: Text('Mis datos y cuenta')),
              if (isAdmin) const PopupMenuItem(value: 'admin', child: Text('Administración')),
              if (info.flavor == Flavor.dev)
                const PopupMenuItem(value: 'gallery', child: Text('Galería de diseño (dev)')),
              if (info.flavor == Flavor.dev)
                const PopupMenuItem(value: 'modern', child: Text('Volver al diseño nuevo (dev)')),
            ],
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Symbols.logout),
            onPressed: () async {
              final uid = ref.read(currentUidProvider);
              if (uid != null) await ref.read(pushServiceProvider).unregister(uid);
              await ref.read(authRepositoryProvider).signOut();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Symbols.child_care),
                  title: const Text('Agregar un menor'),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push(Routes.addPerson);
                  },
                ),
                ListTile(
                  leading: const Icon(Symbols.elderly),
                  title: const Text('Agregar un adulto a cargo'),
                  subtitle: const Text('Por ejemplo, un abuelo que acompañas con su salud'),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push(Routes.addCaredAdult);
                  },
                ),
                ListTile(
                  leading: const Icon(Symbols.favorite),
                  title: const Text('Invitar a otro adulto acudiente'),
                  subtitle: const Text('Por ejemplo, tu pareja'),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push(Routes.inviteSpouse);
                  },
                ),
              ],
            ),
          ),
        ),
        icon: const Icon(Symbols.person_add_alt),
        label: const Text('Agregar persona'),
      ),
      body: AsyncView(
        value: members,
        errorMessage: 'No se pudo cargar el núcleo familiar.',
        onRetry: () => ref.invalidate(householdMembersProvider),
        data: (list) => ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            const ComingOfAgeNotices(),
            const CareNotices(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Tu núcleo familiar', style: Theme.of(context).textTheme.titleLarge),
            ),
            for (final (i, m) in list.indexed)
              ListTile(
                // Cada persona con su color del núcleo, como en el prototipo (Fase 3).
                leading: PersonAvatar(name: m.displayName, colorIndex: i),
                title: Text(m.displayName),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.invited
                          ? 'Invitación pendiente'
                          : switch (m.role) {
                              MemberRole.guardian => 'Acudiente',
                              MemberRole.adult => 'Adulto',
                              MemberRole.dependent => 'Menor a cargo',
                              MemberRole.cared => 'Adulto a cargo',
                            },
                    ),
                    // Correo de invitación (Fase 2.1): al otro acudiente o a quien cumple 18.
                    if (invitations[m.personId] case final inv?) InvitationEmailStatus(invitation: inv),
                  ],
                ),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push(Routes.person(m.personId)),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Ambiente: ${info.flavor.name} · Firebase: ${info.firebaseProjectId}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
