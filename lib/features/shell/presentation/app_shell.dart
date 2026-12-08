import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import '../../household/presentation/household_providers.dart';
import '../../identity/presentation/identity_providers.dart';
import 'add_sheet.dart';
import 'family_providers.dart';
import 'shell_providers.dart';

/// Entrada de la pestaña Salud (`/salud`): lleva a la última persona vista, a tu historia o a la
/// primera del núcleo. Es la ubicación inicial de la pestaña, que no puede tener parámetros.
String? healthTabRedirect(BuildContext context, GoRouterState state) {
  final container = ProviderScope.containerOf(context, listen: false);
  final members = container.read(householdMembersProvider).value ?? const [];
  final target =
      container.read(lastPersonIdProvider) ??
      container.read(myPersonIdProvider) ??
      members.firstOrNull?.personId;
  return target == null ? '/' : '/persona/$target';
}

/// Pestañas de la barra inferior (Fase 1): Inicio, Salud, Documentos, Por revisar (+ en el centro).
abstract final class ShellTab {
  static const home = 0;
  static const health = 1;
  static const documents = 2;
  static const review = 3;
}

/// Marco de la app con la barra inferior siempre visible (Fase 4.1). Cada pestaña conserva su
/// estado gracias a `StatefulShellRoute`; las pantallas de detalle se abren encima, dentro de su pestaña.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell, required this.personId});

  final StatefulNavigationShell shell;

  /// Persona de la ruta actual (`/persona/:pid/...`), si hay una.
  final String? personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Recuerda la última persona vista para que la pestaña Salud vuelva a ella.
    if (personId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(lastPersonIdProvider.notifier).set(personId);
      });
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: AppNavigationBar(
        selectedIndex: shell.currentIndex,
        onSelected: (i) => _select(context, ref, i),
        onAdd: () => showAddSheet(context, personId: personId ?? ref.read(lastPersonIdProvider)),
        addLabel: 'Registrar',
        destinations: [
          const AppNavDestination(icon: Symbols.home, label: 'Inicio'),
          const AppNavDestination(icon: Symbols.favorite, label: 'Salud'),
          const AppNavDestination(icon: Symbols.folder, label: 'Documentos'),
          AppNavDestination(
            icon: Symbols.fact_check,
            label: 'Por revisar',
            badgeCount: ref.watch(familyPendingCountProvider),
          ),
        ],
      ),
    );
  }

  void _select(BuildContext context, WidgetRef ref, int index) {
    final last = ref.read(lastPersonIdProvider);
    // Volver a tocar Salud estando en Salud regresa a la vista de la persona.
    if (index == ShellTab.health && shell.currentIndex == ShellTab.health && last != null) {
      context.go('/persona/$last');
      return;
    }
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }
}
