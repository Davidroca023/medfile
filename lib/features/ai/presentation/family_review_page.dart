import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import '../../shell/presentation/family_providers.dart';
import '../domain/ai_proposal.dart';
import 'review_page.dart';

/// Por revisar de toda la familia (Fase 4.4): lo pendiente de cada persona que puedes leer,
/// agrupado por persona y luego por documento. Confirmar, corregir y descartar son los de siempre.
class FamilyReviewPage extends ConsumerWidget {
  const FamilyReviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final persons = ref.watch(readablePersonsProvider);
    final pending = [for (final r in persons) (r, ref.watch(pendingProposalsProvider(r.person.personId)))];
    final withItems = [
      for (final (r, v) in pending)
        if ((v.value ?? const <AiProposal>[]).isNotEmpty) (r, v.value!),
    ];
    final loading = persons.isEmpty || pending.any((p) => p.$2.isLoading && !p.$2.hasValue);
    final failed = pending.any((p) => p.$2.hasError);

    return Scaffold(
      appBar: AppBar(title: const Text('Por revisar')),
      body: withItems.isEmpty
          ? (loading
                ? const LoadingState()
                : failed
                ? ErrorState(
                    message: 'No se pudieron cargar las propuestas.',
                    onRetry: () {
                      for (final r in persons) {
                        ref.invalidate(pendingProposalsProvider(r.person.personId));
                      }
                    },
                  )
                : const EmptyState(
                    icon: Symbols.task_alt,
                    title: 'Todo al día',
                    message: 'No hay nada pendiente por revisar en tu familia.',
                  ))
          : ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
              children: [
                const Padding(padding: EdgeInsets.all(AppSpacing.lg), child: Text(reviewIntro)),
                for (final (r, list) in withItems) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      AppSpacing.lg,
                      AppSpacing.screen,
                      AppSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        PersonAvatar(name: r.person.fullName, colorIndex: r.colorIndex, radius: 16),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(r.person.fullName, style: Theme.of(context).textTheme.titleMedium),
                          ),
                        ),
                        StatusChip(
                          label: list.length == 1 ? '1 pendiente' : '${list.length} pendientes',
                          kind: StatusKind.info,
                        ),
                      ],
                    ),
                  ),
                  PersonReviewItems(personId: r.person.personId, proposals: list),
                ],
              ],
            ),
    );
  }
}
