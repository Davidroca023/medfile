import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../household/presentation/household_providers.dart';
import '../domain/lab.dart';
import 'lab_form_page.dart';
import 'lab_providers.dart';
import '../../../core/design/components/confirm_dialog.dart';
import '../../../core/design/components/async_view.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/components/paged_list_view.dart';

String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

Color labFlagColor(BuildContext context, LabFlag f) => switch (f) {
      LabFlag.low || LabFlag.high => AppStatusColors.of(context).warning.color,
      LabFlag.normal => AppStatusColors.of(context).success.color,
      LabFlag.unknown => Theme.of(context).colorScheme.onSurfaceVariant,
    };

/// Exámenes de laboratorio confirmados de una persona, agrupados por examen (Fase 3.4).
class LabsPage extends ConsumerWidget {
  const LabsPage({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId)).value;
    final series = ref.watch(labSeriesProvider(personId));
    return Scaffold(
      appBar: AppBar(title: Text('Laboratorio${person == null ? '' : ' · ${person.fullName}'}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openLabForm(context, personId),
        icon: const Icon(Symbols.add),
        label: const Text('Agregar resultado'),
      ),
      body: AsyncView(
        value: series,
        errorMessage: 'No se pudieron cargar los resultados.',
        onRetry: () => ref.invalidate(labSeriesProvider(personId)),
        isEmpty: (list) => list.isEmpty,
        // Texto largo alineado a la izquierda: estado vacío propio.
        empty: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aún no hay resultados de laboratorio.\n\n'
            'Usa "Agregar resultado" para escribirlo a mano, o abre un examen en Documentos y usa '
            '"Leer con IA": cuando confirmes los valores en "Por revisar", aparecen aquí con su '
            'gráfica en el tiempo.',
          ),
        ),
        data: (list) => ListView(
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  for (final s in list)
                    ListTile(
                      title: Text(s.name),
                      subtitle: Text([
                        s.latest.valueLabel,
                        _date(s.latest.date),
                        if (s.results.length > 1) '${s.results.length} resultados',
                      ].join(' · ')),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (s.lastChange case final c? when c != 0)
                          Icon(c > 0 ? Symbols.arrow_upward : Symbols.arrow_downward, size: 18),
                        const SizedBox(width: 4),
                        Text(s.latest.flag.label,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(color: labFlagColor(context, s.latest.flag))),
                      ]),
                      onTap: () => context.push(
                          '/persona/$personId/laboratorio/${Uri.encodeComponent(s.latest.key)}'),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      'Los rangos son los del laboratorio que hizo cada examen. '
                      'Orientativo: no reemplaza la interpretación de tu médico.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Un examen en el tiempo: gráfica con la banda del rango de referencia y la lista de resultados.
class LabTrendPage extends ConsumerWidget {
  const LabTrendPage({super.key, required this.personId, required this.labKey});

  final String personId;
  final String labKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final series = ref.watch(labSeriesProvider(personId)).value?.where((s) => s.latest.key == labKey).firstOrNull;
    if (series == null) {
      return Scaffold(
        appBar: AppBar(),
        body: ref.watch(labSeriesProvider(personId)).isLoading
            ? const Center(child: CircularProgressIndicator())
            : const Center(child: Text('No hay resultados de este examen.')),
      );
    }
    final textTheme = Theme.of(context).textTheme;
    final plot = series.plottable;
    final band = series.referenceBand;
    final newestFirst = series.results.reversed.toList();
    return Scaffold(
      appBar: AppBar(title: Text(series.name)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openLabForm(context, personId, name: series.name, unit: series.mainUnit),
        icon: const Icon(Symbols.add),
        label: const Text('Agregar resultado'),
      ),
      body: PagedListView(
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: newestFirst.length,
        leading: [
          if (plot.length >= 2)
            SizedBox(
              height: 280,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 24, 24, 8),
                child: LabTrendChart(results: plot, low: band.low, high: band.high),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('La gráfica aparece cuando hay al menos dos resultados con valor numérico.'),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              [
                if (series.mainUnit != null) 'Unidad: ${series.mainUnit}.',
                if (band.low != null || band.high != null) 'Franja verde: rango de referencia del examen más reciente.',
                if (series.otherUnitCount > 0)
                  '${series.otherUnitCount} resultado(s) con otra unidad no se grafican para no mezclar escalas.',
                'Orientativo: no reemplaza la interpretación de tu médico.',
              ].join(' '),
              style: textTheme.bodySmall,
            ),
          ),
          const Divider(height: 32),
        ],
        itemBuilder: (context, i) {
          final r = newestFirst[i];
          return ListTile(
            title: Text(r.valueLabel),
            subtitle: Text([
              _date(r.date),
              if (r.rangeLabel != null) 'Ref. ${r.rangeLabel}',
              r.flag.label,
              if (r.manual) 'Escrito a mano',
            ].join(' · ')),
            leading: Icon(Symbols.circle, size: 12, color: labFlagColor(context, r.flag)),
            trailing: IconButton(
              tooltip: 'Eliminar',
              icon: const Icon(Symbols.delete_outline),
              onPressed: () async {
                final ok = await showConfirmDialog(
                  context,
                  title: '¿Eliminar este resultado?',
                  message: 'El documento original no se borra.',
                  confirmLabel: 'Eliminar',
                  destructive: true,
                );
                if (!ok) return;
                try {
                  await ref.read(labRepositoryProvider).delete(personId, r.id);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('No se pudo eliminar el resultado.')));
                  }
                }
              },
            ),
            onTap: r.sourceDocId == null
                ? null
                : () => context.push('/persona/$personId/documentos/${r.sourceDocId}'),
          );
        },
      ),
    );
  }
}

/// Evolución de un examen con la banda del rango de referencia (también en Salud, Fase 4.3).
class LabTrendChart extends StatelessWidget {
  const LabTrendChart({super.key, required this.results, this.low, this.high});

  final List<LabResult> results;
  final double? low;
  final double? high;

  static double _x(DateTime d) => d.millisecondsSinceEpoch / Duration.millisecondsPerDay;

  @override
  Widget build(BuildContext context) {
    final values = [for (final r in results) r.value!, ?low, ?high];
    var minY = values.reduce((a, b) => a < b ? a : b);
    var maxY = values.reduce((a, b) => a > b ? a : b);
    final pad = (maxY - minY).abs() * 0.15 + (maxY.abs() * 0.02) + 0.01;
    minY -= pad;
    maxY += pad;
    final minX = _x(results.first.date), maxX = _x(results.last.date);
    final span = (maxX - minX).clamp(1, double.infinity).toDouble();
    final scheme = Theme.of(context).colorScheme;

    return LineChart(
      LineChartData(
        minX: minX - span * 0.05,
        maxX: maxX + span * 0.05,
        minY: minY,
        maxY: maxY,
        lineTouchData: const LineTouchData(enabled: false),
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        rangeAnnotations: RangeAnnotations(horizontalRangeAnnotations: [
          if (low != null || high != null)
            HorizontalRangeAnnotation(
              y1: low ?? minY,
              y2: high ?? maxY,
              color: AppStatusColors.of(context).success.container.withValues(alpha: 0.6),
            ),
        ]),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 44)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: span / 3,
              getTitlesWidget: (v, meta) {
                if (v == meta.min || v == meta.max) return const SizedBox.shrink();
                final d = DateTime.fromMillisecondsSinceEpoch((v * Duration.millisecondsPerDay).round());
                return Text('${d.month}/${d.year % 100}', style: Theme.of(context).textTheme.labelSmall);
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (final r in results) FlSpot(_x(r.date), r.value!)],
            color: scheme.primary,
            barWidth: 2,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, _, _, i) => FlDotCirclePainter(
                radius: 4,
                color: switch (results[i].flag) {
                  LabFlag.low || LabFlag.high => AppStatusColors.of(context).warning.color,
                  _ => scheme.primary,
                },
                strokeWidth: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
