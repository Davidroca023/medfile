import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_info.dart';
import '../../../core/design/components/person_avatar.dart';
import '../../../core/design/gallery_page.dart';
import '../../../core/flavor.dart';
import '../../../core/router.dart';
import '../../ai/presentation/ai_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../household/presentation/household_providers.dart';
import '../../identity/presentation/identity_providers.dart';
import '../../notifications/push_service.dart';
import 'shell_providers.dart';

/// Menú de perfil (Fase 4.1): tu avatar arriba a la derecha de Inicio. Reúne lo que antes
/// estaba en el menú ⋮ y el botón de cerrar sesión.
class ProfileMenuButton extends ConsumerWidget {
  const ProfileMenuButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(appInfoProvider);
    final aiOn = ref.watch(aiEnabledProvider).value ?? false;
    final isAdmin = ref.watch(isAdminProvider).value ?? false;
    final members = ref.watch(householdMembersProvider).value ?? const [];
    final myPid = ref.watch(myPersonIdProvider);
    final myIndex = members.indexWhere((m) => m.personId == myPid);
    final myName = myIndex >= 0 ? members[myIndex].displayName : '';

    return PopupMenuButton<String>(
      tooltip: 'Tu perfil y opciones',
      icon: PersonAvatar(name: myName, colorIndex: myIndex < 0 ? 0 : myIndex, radius: 18),
      onSelected: (v) async {
        switch (v) {
          case 'ai':
            await toggleAi(context, ref, !aiOn);
          case 'identity':
            context.push(Routes.verifyIdentity);
          case 'account':
            context.push(Routes.account);
          case 'admin':
            context.push(Routes.admin);
          case 'gallery':
            context.push(DesignGalleryPage.route);
          case 'legacy':
            ref.read(legacyDesignProvider.notifier).set(true);
          case 'logout':
            final uid = ref.read(currentUidProvider);
            if (uid != null) await ref.read(pushServiceProvider).unregister(uid);
            await ref.read(authRepositoryProvider).signOut();
        }
      },
      itemBuilder: (_) => [
        if (myName.isNotEmpty)
          PopupMenuItem(enabled: false, child: Text(myName, style: Theme.of(context).textTheme.titleSmall)),
        CheckedPopupMenuItem(value: 'ai', checked: aiOn, child: const Text('Lectura de documentos con IA')),
        const PopupMenuItem(
          value: 'identity',
          child: ListTile(leading: Icon(Symbols.verified_user), title: Text('Mi identidad')),
        ),
        const PopupMenuItem(
          value: 'account',
          child: ListTile(leading: Icon(Symbols.manage_accounts), title: Text('Mi cuenta')),
        ),
        if (isAdmin)
          const PopupMenuItem(
            value: 'admin',
            child: ListTile(leading: Icon(Symbols.admin_panel_settings), title: Text('Administración')),
          ),
        if (info.flavor == Flavor.dev) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'gallery',
            child: ListTile(leading: Icon(Symbols.palette), title: Text('Galería de diseño (dev)')),
          ),
          const PopupMenuItem(
            value: 'legacy',
            child: ListTile(leading: Icon(Symbols.history), title: Text('Ver diseño anterior (dev)')),
          ),
        ],
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'logout',
          child: ListTile(leading: Icon(Symbols.logout), title: Text('Cerrar sesión')),
        ),
      ],
    );
  }
}
