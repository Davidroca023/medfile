import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_info.dart';
import '../../auth/presentation/auth_providers.dart';

/// Inicio provisional (paso 1.1): confirma la sesión y permite cerrarla.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final info = ref.watch(appInfoProvider);
    final textTheme = Theme.of(context).textTheme;
    final name = user?.displayName ?? user?.email ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(info.flavor.appTitle),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Hola, $name', style: textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('Ambiente: ${info.flavor.name} · Firebase: ${info.firebaseProjectId}',
                style: textTheme.bodyMedium),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar sesión'),
            ),
          ],
        ),
      ),
    );
  }
}
