import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/clinical_providers.dart';
import '../../documents/presentation/documents_providers.dart';
import '../../growth/presentation/growth_providers.dart';
import '../../household/presentation/household_providers.dart';
import '../../symptoms/presentation/symptoms_page.dart' show symptomsProvider;
import '../domain/timeline.dart';
import '../../../core/design/design.dart';

IconData timelineIcon(TimelineKind k) => switch (k) {
  TimelineKind.document => Symbols.description,
  TimelineKind.allergy => Symbols.warning_amber,
  TimelineKind.medication => Symbols.medication,
  TimelineKind.condition => Symbols.assignment,
  TimelineKind.immunization => Symbols.vaccines,
  TimelineKind.measurement => Symbols.show_chart,
  TimelineKind.symptom => Symbols.sick,
};

/// Todo lo de una persona ordenado por fecha, con filtros por tipo.
class TimelinePage extends ConsumerStatefulWidget {
  const TimelinePage({super.key, required this.personId});
  final String personId;

  @override
  ConsumerState<TimelinePage> createState() => _TimelinePageState();
}

class _TimelinePageState extends ConsumerState<TimelinePage> {
  final Set<TimelineKind> _selected = {};

  @override
  Widget build(BuildContext context) {
    final pid = widget.personId;
    final person = ref.watch(personProvider(pid)).value;
    final docs = ref.watch(documentsProvider(pid));
    final measures = ref.watch(measurementsProvider(pid));
    final symptoms = ref.watch(symptomsProvider(pid));
    final records = [for (final t in RecordType.values) ref.watch(clinicalRecordsProvider((pid, t)))];
    final loading = docs.isLoading || measures.isLoading || records.any((r) => r.isLoading);

    final entries = buildTimeline(
      personId: pid,
      documents: docs.value ?? const [],
      records: [for (final r in records) ...?r.value],
      measurements: measures.value ?? const [],
      symptoms: symptoms.value ?? const [],
      only: _selected.isEmpty ? null : _selected,
    );

    Widget item(BuildContext context, int i) {
      final e = entries[i];
      final header = monthHeader(e.date);
      final date = '${e.date.day}/${e.date.month}/${e.date.year}';
      final tile = RecordTile(
        icon: timelineIcon(e.kind),
        title: e.title,
        // La fecha va una sola vez aunque el subtítulo del registro ya la traiga.
        subtitleParts: [date, ...e.subtitle.split(' · ').where((x) => x != date)],
        onTap: () => context.push(e.route),
      );
      // El encabezado del mes va antes del primer registro de ese mes.
      if (i > 0 && monthHeader(entries[i - 1].date) == header) return tile;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              header[0].toUpperCase() + header.substring(1),
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: Theme.of(context).colorScheme.primary),
            ),
          ),
          tile,
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('Línea de tiempo${person == null ? '' : ' · ${person.fullName}'}')),
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpacing.xs),
              children: [
                for (final k in TimelineKind.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      avatar: Icon(timelineIcon(k), size: 18),
                      label: Text(k.label),
                      selected: _selected.contains(k),
                      onSelected: (s) => setState(() => s ? _selected.add(k) : _selected.remove(k)),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: loading && entries.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : entries.isEmpty
                ? const EmptyState(icon: Symbols.timeline, title: 'Aún no hay nada con fecha para mostrar')
                : PagedListView(
                    key: ValueKey(([for (final k in _selected) k.name]..sort()).join(',')),
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: entries.length,
                    itemBuilder: item,
                  ),
          ),
        ],
      ),
    );
  }
}
