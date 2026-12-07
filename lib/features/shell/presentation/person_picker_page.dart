import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import '../../household/domain/household.dart';
import '../../household/presentation/household_providers.dart';

/// Pestañas Documentos y Por revisar mientras llega la vista de toda la familia (Fase 4.4):
/// eliges la persona y se abre su lista de siempre. Solo aparecen historias que puedes leer.
class PersonPickerPage extends ConsumerWidget {
  const PersonPickerPage({super.key, required this.title, required this.subtitle, required this.pathFor});

  final String title;
  final String subtitle;

  /// Ruta a abrir para la persona elegida.
  final String Function(String personId) pathFor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(householdMembersProvider);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: AsyncView<List<HouseholdMember>>(
        value: members,
        errorMessage: 'No se pudo cargar el núcleo familiar.',
        onRetry: () => ref.invalidate(householdMembersProvider),
        data: (list) {
          final readable = [
            for (final (i, m) in list.indexed)
              if (ref.watch(personProvider(m.personId)).value case final p?) (i, m, p),
          ];
          if (readable.isEmpty) {
            return const EmptyState(icon: Symbols.folder_off, title: 'Aún no hay historias para mostrar');
          }
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.screen),
            children: [
              Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.md),
              for (final (i, m, p) in readable)
                PersonCard(
                  name: p.fullName.isEmpty ? m.displayName : p.fullName,
                  subtitle: p.isMe ? 'Tú' : null,
                  colorIndex: i,
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => context.push(pathFor(m.personId)),
                ),
            ],
          );
        },
      ),
    );
  }
}
