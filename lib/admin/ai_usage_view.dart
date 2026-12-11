import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/design.dart';
import '../features/ai/domain/ai_usage.dart';
import '../features/identity/presentation/identity_providers.dart';

/// "IA y costos" del portal (Fase 6.4, D36): uso por día y familias que más gastan, solo con
/// conteos. Los núcleos se muestran por su identificador, nunca por nombre.
class AdminAiUsageView extends ConsumerWidget {
  const AdminAiUsageView({super.key, this.now});

  /// Para pruebas; por defecto, ahora.
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(aiUsageProvider);
    return AsyncView<List<AiUsageDay>>(
      value: usage,
      errorMessage: 'No se pudo cargar el uso de IA.',
      onRetry: () => ref.invalidate(aiUsageProvider),
      isEmpty: (rows) => rows.isEmpty,
      empty: () => const EmptyState(
        icon: Symbols.monitoring,
        title: 'Aún no hay uso de IA',
        message:
            'Cada lectura con IA suma aquí llamadas, tokens y costo estimado por familia y día. '
            'La IA se activa cuando esté la cuenta de Anthropic.',
      ),
      data: (rows) {
        final today = colombiaDay(now ?? DateTime.now());
        final days = totalsByDay(rows);
        final todayTotal = days.where((d) => d.date == today).firstOrNull;
        final cost = days.fold(0.0, (s, d) => s + d.costUsd);
        final unpriced = days.fold(0, (s, d) => s + d.unpricedCalls);
        final families = rows.map((r) => r.householdId).toSet().length;
        final text = Theme.of(context).textTheme;
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                _Stat(label: 'Llamadas hoy', value: '${todayTotal?.calls ?? 0}', icon: Symbols.today),
                _Stat(label: 'Costo 30 días', value: usd(cost), icon: Symbols.payments),
                _Stat(label: 'Familias que la usaron', value: '$families', icon: Symbols.family_restroom),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Text(
                [
                  'Costo estimado con precios de lista; la factura real está en la consola de Anthropic.',
                  'Límite: 30 lecturas por familia y día, ajustable en config/ai (dailyLimitPerHousehold).',
                  if (unpriced > 0) '$unpriced llamada(s) con un modelo sin precio conocido no suman costo.',
                ].join(' '),
                style: text.bodySmall,
              ),
            ),
            const SectionHeader(
              title: 'Por día',
              padding: EdgeInsets.only(top: AppSpacing.lg),
            ),
            for (final d in days)
              RecordTile(
                icon: Symbols.calendar_today,
                title: d.date,
                subtitleParts: [
                  d.calls == 1 ? '1 llamada' : '${d.calls} llamadas',
                  if (d.errors > 0) d.errors == 1 ? '1 error' : '${d.errors} errores',
                  '${d.tokens} tokens',
                  d.households == 1 ? '1 familia' : '${d.households} familias',
                ],
                trailing: Text(usd(d.costUsd), style: text.titleSmall),
              ),
            const SectionHeader(
              title: 'Familias con más gasto',
              padding: EdgeInsets.only(top: AppSpacing.lg),
            ),
            for (final (id, calls, c) in topHouseholds(rows))
              RecordTile(
                icon: Symbols.home,
                title: 'Núcleo ${id.length > 8 ? '${id.substring(0, 8)}…' : id}',
                subtitleParts: [calls == 1 ? '1 llamada' : '$calls llamadas'],
                trailing: Text(usd(c), style: text.titleSmall),
              ),
          ],
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: 220,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon),
              const SizedBox(height: AppSpacing.sm),
              Text(value, style: text.headlineSmall),
              Text(label, style: text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
