import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../household/domain/household.dart';
import '../../household/presentation/household_providers.dart';
import '../domain/growth.dart';
import 'growth_providers.dart';
import '../../../core/design/components/app_date_picker.dart';
import '../../../core/design/components/confirm_dialog.dart';
import '../../../core/design/components/async_view.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/components/inline_error.dart';

/// Crecimiento de una persona: curvas de la OMS y sus medidas (Fase 2.2).
class GrowthPage extends ConsumerWidget {
  const GrowthPage({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId)).value;
    final measurements = ref.watch(measurementsProvider(personId));

    return DefaultTabController(
      length: GrowthIndicator.values.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Crecimiento${person == null ? '' : ' · ${person.fullName}'}'),
          bottom: TabBar(
            isScrollable: true,
            tabs: [for (final i in GrowthIndicator.values) Tab(text: i.label)],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => showAddMeasurementSheet(context, personId),
          icon: const Icon(Symbols.add),
          label: const Text('Agregar medida'),
        ),
        body: person == null
            ? const Center(child: CircularProgressIndicator())
            : AsyncView(
                value: measurements,
                errorMessage: 'No se pudieron cargar las medidas.',
                onRetry: () => ref.invalidate(measurementsProvider(personId)),
                data: (list) {
                  final all = [...list, ...deriveBmi(list)];
                  return TabBarView(children: [
                    for (final ind in GrowthIndicator.values)
                      _IndicatorView(
                        person: person,
                        indicator: ind,
                        measurements: all.where((m) => m.indicator == ind).toList(),
                      ),
                  ]);
                },
              ),
      ),
    );
  }
}

class _IndicatorView extends ConsumerWidget {
  const _IndicatorView({required this.person, required this.indicator, required this.measurements});

  final PersonSummary person;
  final GrowthIndicator indicator;
  final List<Measurement> measurements;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final birth = DateTime.tryParse(person.birthDate);
    final sex = whoSex(person.sexAtBirth);
    final table = sex == null ? null : ref.watch(whoTableProvider((indicator, sex))).value;
    final textTheme = Theme.of(context).textTheme;

    final rows = [
      for (final m in measurements.reversed)
        () {
          final months = birth == null ? null : ageInMonths(birth, m.date);
          final p = months == null ? null : table?.at(months);
          final z = p == null ? null : zScore(p, m.value, adjustTails: indicator.adjustsTails);
          return (m, months, z);
        }(),
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(indicator.chartTitle, style: textTheme.titleMedium),
        ),
        if (sex == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Las curvas de la OMS requieren sexo al nacer femenino o masculino.'),
          )
        else if (birth == null)
          const Padding(padding: EdgeInsets.all(16), child: Text('Falta la fecha de nacimiento.'))
        else if (table == null)
          const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()))
        else
          SizedBox(
            height: 300,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 24, 8),
              child: GrowthChart(table: table, birth: birth, measurements: measurements, indicator: indicator),
            ),
          ),
        if (sex != null && birth != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Líneas: mediana (verde), ±2 DE (naranja) y ±3 DE (rojo). '
              'Edad ${indicator.minMonths ~/ 12}–${indicator.maxMonths ~/ 12} años. '
              'Orientativo: no reemplaza la valoración del pediatra.',
              style: textTheme.bodySmall,
            ),
          ),
        const Divider(height: 32),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(indicator == GrowthIndicator.bmi
                ? 'El IMC se calcula cuando registras peso y talla el mismo día.'
                : 'Aún no hay medidas de ${indicator.label.toLowerCase()}.'),
          ),
        for (final (m, months, z) in rows)
          ListTile(
            title: Text('${m.value.toStringAsFixed(1)} ${indicator.unit}'),
            subtitle: Text([
              '${m.date.day}/${m.date.month}/${m.date.year}',
              if (months != null) _ageLabel(months),
              if (z != null) 'P${percentile(z).toStringAsFixed(0)} · z ${z.toStringAsFixed(2)}',
              if (z != null) interpret(indicator, z),
              if (z == null && months != null) 'fuera del rango de la OMS',
            ].join(' · ')),
            trailing: indicator == GrowthIndicator.bmi
                ? null
                : IconButton(
                    tooltip: 'Eliminar',
                    icon: const Icon(Symbols.delete_outline),
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        context,
                        title: '¿Eliminar esta medida?',
                        confirmLabel: 'Eliminar',
                        destructive: true,
                      );
                      if (ok) {
                        await ref.read(growthRepositoryProvider).delete(person.personId, m.id);
                      }
                    },
                  ),
          ),
      ],
    );
  }
}

String _ageLabel(double months) {
  final y = months ~/ 12;
  final mo = (months % 12).floor();
  if (y == 0) return '$mo meses';
  return mo == 0 ? '$y años' : '$y a $mo m';
}

/// Curvas de la OMS con las medidas de la persona (también en la vista de Salud, Fase 4.3).
class GrowthChart extends StatelessWidget {
  const GrowthChart({super.key, required this.table, required this.birth, required this.measurements, required this.indicator});

  final LmsTable table;
  final DateTime birth;
  final List<Measurement> measurements;
  final GrowthIndicator indicator;

  @override
  Widget build(BuildContext context) {
    // Ventana de edad: desde el inicio de la tabla hasta un poco después de la última medida.
    final ages = measurements.map((m) => ageInMonths(birth, m.date)).toList();
    final nowAge = ageInMonths(birth, DateTime.now());
    final maxX = ([...ages, nowAge, table.minMonths + 12].reduce((a, b) => a > b ? a : b) + 6)
        .clamp(table.minMonths + 6, table.maxMonths)
        .toDouble();
    final minX = table.minMonths;

    LineChartBarData curve(double z, Color color, {bool dashed = false}) => LineChartBarData(
          spots: [
            for (final p in table.points.where((p) => p.months >= minX && p.months <= maxX))
              FlSpot(p.months, p.valueAt(z)),
          ],
          isCurved: true,
          color: color,
          barWidth: z == 0 ? 2 : 1.2,
          dashArray: dashed ? [4, 4] : null,
          dotData: const FlDotData(show: false),
        );

    final points = [
      for (final m in measurements)
        if (ageInMonths(birth, m.date) >= minX && ageInMonths(birth, m.date) <= maxX)
          FlSpot(ageInMonths(birth, m.date), m.value),
    ];

    final scheme = Theme.of(context).colorScheme;
    final status = AppStatusColors.of(context);
    final labelStyle = Theme.of(context).textTheme.labelSmall;
    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        lineTouchData: const LineTouchData(enabled: false),
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            axisNameWidget: Text(indicator.unit),
            sideTitles: const SideTitles(showTitles: true, reservedSize: 40),
          ),
          bottomTitles: AxisTitles(
            axisNameWidget: Text(maxX - minX > 36 ? 'Edad (años)' : 'Edad (meses)'),
            sideTitles: SideTitles(
              showTitles: true,
              interval: maxX - minX > 36 ? 12 : 6,
              getTitlesWidget: (v, meta) => Text(
                maxX - minX > 36 ? '${(v / 12).round()}' : '${v.round()}',
                style: labelStyle,
              ),
            ),
          ),
        ),
        lineBarsData: [
          // Curvas de la OMS con los colores de estado: ±3 DE error, ±2 DE alerta, mediana éxito.
          curve(-3, status.error.color, dashed: true),
          curve(-2, status.warning.color),
          curve(0, status.success.color),
          curve(2, status.warning.color),
          curve(3, status.error.color, dashed: true),
          LineChartBarData(
            spots: points,
            color: scheme.primary,
            barWidth: 2,
            dotData: const FlDotData(show: true),
          ),
        ],
      ),
    );
  }
}

/// Abre el formulario de medidas (también desde el botón + de la barra, Fase 4).
Future<void> showAddMeasurementSheet(BuildContext context, String personId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddMeasurementSheet(personId: personId),
    );

/// Formulario para registrar medidas de una misma fecha.
class _AddMeasurementSheet extends ConsumerStatefulWidget {
  const _AddMeasurementSheet({required this.personId});
  final String personId;

  @override
  ConsumerState<_AddMeasurementSheet> createState() => _AddMeasurementSheetState();
}

class _AddMeasurementSheetState extends ConsumerState<_AddMeasurementSheet> {
  final _controllers = {for (final i in measuredIndicators) i: TextEditingController()};
  DateTime _date = DateTime.now();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final values = <GrowthIndicator, double>{};
    for (final e in _controllers.entries) {
      final t = e.value.text.trim().replaceAll(',', '.');
      if (t.isEmpty) continue;
      final v = double.tryParse(t);
      if (v == null) {
        setState(() => _error = '${e.key.label}: escribe un número.');
        return;
      }
      values[e.key] = v;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(growthRepositoryProvider).add(widget.personId, _date, values);
      if (mounted) Navigator.pop(context);
    } on GrowthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Agregar medida', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('Llena solo las medidas que tomaste ese día.'),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Symbols.event),
            label: Text('Fecha: ${_date.day}/${_date.month}/${_date.year}'),
            onPressed: () async {
              final d = await showAppDatePicker(context, initialDate: _date, yearsBack: 20);
              if (d != null) setState(() => _date = d);
            },
          ),
          const SizedBox(height: 12),
          for (final i in measuredIndicators) ...[
            TextField(
              controller: _controllers[i],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: '${i.label} (${i.unit})',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_error != null)
            InlineError(_error!),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}
