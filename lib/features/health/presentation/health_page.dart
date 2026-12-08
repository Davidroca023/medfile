import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import '../../../core/router.dart' show Routes;
import '../../ai/presentation/review_page.dart' show pendingProposalsProvider;
import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/clinical_providers.dart';
import '../../clinical/presentation/records_page.dart' show recordIcon;
import '../../documents/presentation/documents_providers.dart';
import '../../export/domain/history_report.dart' show ageLabel;
import '../../growth/domain/growth.dart';
import '../../growth/presentation/growth_page.dart' show GrowthChart;
import '../../growth/presentation/growth_providers.dart';
import '../../household/domain/household.dart';
import '../../household/presentation/care_widgets.dart';
import '../../household/presentation/coming_of_age_widgets.dart';
import '../../household/presentation/household_providers.dart';
import '../../household/presentation/person_access_page.dart';
import '../../identity/presentation/verify_identity_page.dart';
import '../../labs/domain/lab.dart';
import '../../labs/presentation/lab_providers.dart';
import '../../labs/presentation/labs_page.dart' show LabTrendChart, labFlagColor;
import '../../shell/presentation/profile_menu.dart';
import '../../symptoms/presentation/symptoms_page.dart' show symptomsProvider;
import '../../timeline/domain/timeline.dart';
import '../../timeline/presentation/timeline_page.dart' show timelineIcon;

String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

/// Vista de Salud de una persona (Fase 4.3): resumen, lo importante de un vistazo y acceso
/// rápido a cada sección. Solo lee lo que esta cuenta ya puede leer; no cambia datos ni reglas.
class HealthPage extends ConsumerWidget {
  const HealthPage({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId));
    final members = ref.watch(householdMembersProvider).value ?? const <HouseholdMember>[];
    final index = members.indexWhere((m) => m.personId == personId);
    final colorIndex = index < 0 ? 0 : index;
    final name = person.value?.fullName ?? (index < 0 ? 'Salud' : members[index].displayName);

    return Scaffold(
      appBar: AppBar(
        title: _PersonSelectorTitle(name: name, personId: personId),
        actions: [
          if (person.value != null)
            IconButton(
              tooltip: 'Acceso',
              icon: const Icon(Symbols.shield_person),
              onPressed: () => context.push(PersonAccessPage.route(personId)),
            ),
          const ProfileMenuButton(),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: AsyncView(
        value: person,
        errorMessage: 'No se pudo cargar la persona.',
        onRetry: () => ref.invalidate(personProvider(personId)),
        data: (p) {
          if (p == null) {
            return const EmptyState(
              icon: Symbols.lock,
              title: 'Sin acceso',
              message: 'No tienes acceso a la historia clínica de esta persona. Quien la administra puede darte acceso.',
            );
          }
          return _HealthBody(person: p, colorIndex: colorIndex);
        },
      ),
    );
  }
}

/// Título que abre el selector de persona.
class _PersonSelectorTitle extends StatelessWidget {
  const _PersonSelectorTitle({required this.name, required this.personId});

  final String name;
  final String personId;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Cambiar de persona. Ahora: $name',
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadii.sm),
      onTap: () => showPersonSelector(context, current: personId),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: AppSpacing.xs),
            const Icon(Symbols.expand_more),
          ],
        ),
      ),
    ),
  );
}

/// Hoja para cambiar de persona: solo las historias que esta cuenta puede ver.
Future<void> showPersonSelector(BuildContext context, {String? current}) => showAppBottomSheet<void>(
  context,
  title: '¿De quién quieres ver la salud?',
  builder: (ctx) => Consumer(
    builder: (ctx, ref, _) {
      final members = ref.watch(householdMembersProvider).value ?? const <HouseholdMember>[];
      return Column(
        children: [
          for (final (i, m) in members.indexed)
            if (ref.watch(personProvider(m.personId)).value case final p?)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: PersonCard(
                  name: p.fullName,
                  subtitle: switch (DateTime.tryParse(p.birthDate)) {
                    final b? => ageLabel(b, DateTime.now()),
                    null => null,
                  },
                  colorIndex: i,
                  selected: m.personId == current,
                  onTap: () {
                    Navigator.pop(ctx);
                    context.go(Routes.person(m.personId));
                  },
                ),
              ),
        ],
      );
    },
  ),
);

class _HealthBody extends ConsumerWidget {
  const _HealthBody({required this.person, required this.colorIndex});

  final PersonSummary person;
  final int colorIndex;

  String get pid => person.personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    List<ClinicalRecord> records(RecordType t) =>
        ref.watch(clinicalRecordsProvider((pid, t))).value ?? const <ClinicalRecord>[];
    final meds = records(RecordType.medication);
    final allergies = records(RecordType.allergy);
    final conditions = records(RecordType.condition);
    final vaccines = records(RecordType.immunization);
    final family = records(RecordType.familyHistory);
    final measurements = ref.watch(measurementsProvider(pid)).value ?? const <Measurement>[];
    final labs = ref.watch(labSeriesProvider(pid)).value ?? const <LabSeries>[];
    final symptoms = ref.watch(symptomsProvider(pid)).value ?? const [];
    final documents = ref.watch(documentsProvider(pid)).value ?? const [];
    final pending = ref.watch(pendingProposalsProvider(pid)).value?.length ?? 0;

    final activeMeds = meds.where((m) => m.values['active'] == true).toList();
    final activeConditions = conditions.where((c) => c.values['status'] != 'resolved').toList();
    final severe = [
      for (final a in allergies)
        if (a.values['severity'] == 'severe') a.title,
    ];
    final birth = DateTime.tryParse(person.birthDate);
    final now = DateTime.now();
    final months = birth == null ? null : ageInMonths(birth, now);
    final minor = months != null && months < 18 * 12;

    Measurement? latest(GrowthIndicator i) => measurements
        .where((m) => m.indicator == i)
        .fold<Measurement?>(null, (best, m) => best == null || m.date.isAfter(best.date) ? m : best);

    final kpis = minor
        ? [
            _Kpi(
              icon: Symbols.height,
              label: 'Talla',
              value: _measureValue(latest(GrowthIndicator.height)),
              detail: _measureDate(latest(GrowthIndicator.height)),
            ),
            _Kpi(
              icon: Symbols.monitor_weight,
              label: 'Peso',
              value: _measureValue(latest(GrowthIndicator.weight)),
              detail: _measureDate(latest(GrowthIndicator.weight)),
            ),
            _Kpi(icon: Symbols.medication, label: 'Medicamentos activos', value: '${activeMeds.length}'),
            _Kpi(icon: Symbols.vaccines, label: 'Vacunas registradas', value: '${vaccines.length}'),
          ]
        : [
            _Kpi(icon: Symbols.medication, label: 'Medicamentos activos', value: '${activeMeds.length}'),
            _Kpi(
              icon: Symbols.assignment,
              label: 'Diagnósticos activos',
              value: '${activeConditions.length}',
            ),
            _Kpi(icon: Symbols.warning, label: 'Alergias', value: '${allergies.length}'),
            _Kpi(icon: Symbols.vaccines, label: 'Vacunas registradas', value: '${vaccines.length}'),
          ];

    final timeline = buildTimeline(
      personId: pid,
      documents: documents,
      records: [...meds, ...allergies, ...conditions, ...vaccines],
      measurements: measurements,
      symptoms: symptoms,
    ).take(5).toList();

    void open(String path) => context.push('/persona/$pid/$path');

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.screen, AppSpacing.sm, AppSpacing.screen, 0),
          child: _Hero(person: person, colorIndex: colorIndex, severeAllergies: severe),
        ),
        // Avisos de siempre (identidad, mayoría de edad y cuidado).
        CaregiverVerifyHint(person: person, onOpen: () => context.push(Routes.verifyIdentity)),
        ComingOfAgeCard(person: person),
        CareCard(person: person),
        if (person.isMe && person.parentsDecision == 'pending') ParentsDecisionCard(person: person),
        if (pending > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: ListTile(
              leading: const Icon(Symbols.fact_check),
              title: Text(pending == 1 ? '1 dato por revisar' : '$pending datos por revisar'),
              subtitle: const Text('De la IA o de un archivo importado, esperan tu confirmación'),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () => open('por-revisar'),
            ),
          ),
        const SectionHeader(title: 'De un vistazo'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
          child: _KpiGrid(kpis: kpis),
        ),
        if (minor)
          _GrowthSection(person: person, measurements: measurements, onOpen: () => open('crecimiento')),
        if (labs.isNotEmpty) _LabsSection(personId: pid, series: labs, onOpen: () => open('laboratorio')),
        _RecordSection(
          type: RecordType.medication,
          records: activeMeds.isNotEmpty ? activeMeds : meds,
          title: activeMeds.isNotEmpty ? 'Medicamentos activos' : 'Medicamentos',
          personId: pid,
          canWrite: person.canWrite,
        ),
        _RecordSection(
          type: RecordType.allergy,
          records: allergies,
          personId: pid,
          canWrite: person.canWrite,
        ),
        _RecordSection(
          type: RecordType.condition,
          records: conditions,
          personId: pid,
          canWrite: person.canWrite,
        ),
        _RecordSection(
          type: RecordType.immunization,
          records: vaccines,
          personId: pid,
          canWrite: person.canWrite,
        ),
        SectionHeader(title: 'Síntomas', actionLabel: 'Ver todo', onAction: () => open('sintomas')),
        if (symptoms.isEmpty)
          const _EmptyLine('Aún no hay síntomas registrados.')
        else
          for (final s in symptoms.take(3))
            RecordTile(
              icon: Symbols.sick,
              title: s.description,
              statusLabel: s.severity.label,
              subtitleParts: [_date(s.onset)],
              onTap: () => open('sintomas'),
            ),
        SectionHeader(
          title: 'Familia y antecedentes',
          actionLabel: 'Ver todo',
          onAction: () => open('familia'),
        ),
        _EmptyLine(
          family.isEmpty
              ? 'Aún no hay antecedentes familiares.'
              : family.length == 1
              ? '1 antecedente familiar registrado.'
              : '${family.length} antecedentes familiares registrados.',
        ),
        const SectionHeader(title: 'Todo de esta persona'),
        for (final (icon, title, path) in [
          (Symbols.folder_open, 'Documentos', 'documentos'),
          (Symbols.biotech, 'Laboratorio', 'laboratorio'),
          (Symbols.show_chart, 'Crecimiento', 'crecimiento'),
          (Symbols.timeline, 'Línea de tiempo', 'linea-de-tiempo'),
        ])
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            trailing: const Icon(Symbols.chevron_right),
            onTap: () => open(path),
          ),
        SectionHeader(
          title: 'Última actividad',
          actionLabel: timeline.isEmpty ? null : 'Ver todo',
          onAction: () => open('linea-de-tiempo'),
        ),
        if (timeline.isEmpty)
          const _EmptyLine('Aún no hay nada con fecha para mostrar.')
        else
          for (final e in timeline)
            RecordTile(
              icon: timelineIcon(e.kind),
              title: e.title,
              // La fecha va una sola vez aunque el subtítulo del registro ya la traiga.
              subtitleParts: [_date(e.date), ...e.subtitle.split(' · ').where((x) => x != _date(e.date))],
              onTap: () => context.push(e.route),
            ),
      ],
    );
  }
}

String _measureValue(Measurement? m) =>
    m == null ? 'Sin dato' : '${m.value.toStringAsFixed(1)} ${m.indicator.unit}';
String? _measureDate(Measurement? m) => m == null ? null : _date(m.date);

/// Cabecera: quién es, edad y alergias graves; y a mano Compartir y Acceso.
class _Hero extends StatelessWidget {
  const _Hero({required this.person, required this.colorIndex, required this.severeAllergies});

  final PersonSummary person;
  final int colorIndex;
  final List<String> severeAllergies;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final birth = DateTime.tryParse(person.birthDate);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PersonAvatar(name: person.fullName, colorIndex: colorIndex, radius: 28),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(header: true, child: Text(person.fullName, style: text.titleLarge)),
                      if (birth != null)
                        Text(
                          '${ageLabel(birth, DateTime.now())} · nació el ${_date(birth)}',
                          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (severeAllergies.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final a in severeAllergies)
                    StatusChip(label: 'Alergia grave: $a', kind: StatusKind.error, icon: Symbols.warning),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (person.canShare)
                  AppButton(
                    label: 'Compartir con el médico',
                    icon: Symbols.qr_code_2,
                    onPressed: () => context.push('/persona/${person.personId}/compartir'),
                  ),
                AppButton(
                  label: 'Acceso',
                  icon: Symbols.shield_person,
                  variant: AppButtonVariant.secondary,
                  onPressed: () => context.push(PersonAccessPage.route(person.personId)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Kpi {
  const _Kpi({required this.icon, required this.label, required this.value, this.detail});
  final IconData icon;
  final String label;
  final String value;
  final String? detail;
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.kpis});
  final List<_Kpi> kpis;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget tile(_Kpi k) => Semantics(
      container: true,
      label: '${k.label}: ${k.value}${k.detail == null ? '' : ', ${k.detail}'}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(k.icon, color: scheme.primary, size: 20),
            const SizedBox(height: AppSpacing.sm),
            Text(k.value, style: text.titleLarge),
            Text(k.label, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            if (k.detail != null)
              Text(k.detail!, style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
    return Column(
      spacing: AppSpacing.sm,
      children: [
        for (var i = 0; i < kpis.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sm,
              children: [
                Expanded(child: tile(kpis[i])),
                Expanded(child: i + 1 < kpis.length ? tile(kpis[i + 1]) : const SizedBox()),
              ],
            ),
          ),
      ],
    );
  }
}

/// Curva de la OMS compacta: peso hasta los 10 años, talla después.
class _GrowthSection extends ConsumerWidget {
  const _GrowthSection({required this.person, required this.measurements, required this.onOpen});

  final PersonSummary person;
  final List<Measurement> measurements;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final birth = DateTime.tryParse(person.birthDate);
    final sex = whoSex(person.sexAtBirth);
    final months = birth == null ? 0.0 : ageInMonths(birth, DateTime.now());
    final indicator = months < GrowthIndicator.weight.maxMonths
        ? GrowthIndicator.weight
        : GrowthIndicator.height;
    final points = measurements.where((m) => m.indicator == indicator).toList();
    final table = sex == null ? null : ref.watch(whoTableProvider((indicator, sex))).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: 'Crecimiento', actionLabel: 'Ver todo', onAction: onOpen),
        if (birth == null || sex == null)
          const _EmptyLine('Las curvas de la OMS necesitan fecha de nacimiento y sexo al nacer.')
        else if (points.isEmpty)
          _EmptyLine('Aún no hay medidas de ${indicator.label.toLowerCase()}.')
        else if (table != null)
          Semantics(
            label: '${indicator.chartTitle}, ${points.length} medidas. Abre Crecimiento para ver el detalle.',
            excludeSemantics: true,
            child: SizedBox(
              height: 200,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.xl, 0),
                child: GrowthChart(table: table, birth: birth, measurements: points, indicator: indicator),
              ),
            ),
          )
        else
          const SizedBox(height: 200, child: LoadingState()),
      ],
    );
  }
}

/// Laboratorio: la gráfica del examen más reciente con historia y los últimos valores.
class _LabsSection extends StatelessWidget {
  const _LabsSection({required this.personId, required this.series, required this.onOpen});

  final String personId;
  final List<LabSeries> series;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final byDate = [...series]..sort((a, b) => b.latest.date.compareTo(a.latest.date));
    final trend = byDate.where((s) => s.plottable.length >= 2).firstOrNull;
    final band = trend?.referenceBand;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: 'Laboratorio', actionLabel: 'Ver todo', onAction: onOpen),
        if (trend != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Text(trend.name, style: Theme.of(context).textTheme.titleSmall),
          ),
          Semantics(
            label: 'Evolución de ${trend.name}, ${trend.plottable.length} resultados.',
            excludeSemantics: true,
            child: SizedBox(
              height: 180,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.xl, 0),
                child: LabTrendChart(results: trend.plottable, low: band?.low, high: band?.high),
              ),
            ),
          ),
        ],
        for (final s in byDate.take(3))
          RecordTile(
            icon: Symbols.biotech,
            title: s.name,
            subtitleParts: [s.latest.valueLabel, _date(s.latest.date)],
            trailing: Text(
              s.latest.flag.label,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: labFlagColor(context, s.latest.flag)),
            ),
            onTap: () => context.push('/persona/$personId/laboratorio/${Uri.encodeComponent(s.latest.key)}'),
          ),
      ],
    );
  }
}

/// Los tres registros más recientes de un tipo, con "Ver todo" y "Agregar".
class _RecordSection extends StatelessWidget {
  const _RecordSection({
    required this.type,
    required this.records,
    required this.personId,
    required this.canWrite,
    this.title,
  });

  final RecordType type;
  final List<ClinicalRecord> records;
  final String personId;
  final bool canWrite;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final base = '/persona/$personId/registros/${type.name}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: title ?? type.plural,
          actionLabel: records.isEmpty ? (canWrite ? 'Agregar' : null) : 'Ver todo',
          onAction: () => context.push(records.isEmpty ? '$base/nuevo' : base),
        ),
        if (records.isEmpty)
          _EmptyLine('Sin registros de ${type.plural.toLowerCase()}.')
        else
          for (final r in records.take(3))
            RecordTile(
              icon: recordIcon(type),
              title: r.title,
              subtitleParts: [r.subtitle],
              hasAttachment: r.sourceDocId != null,
              onTap: () => context.push('$base/${r.id}'),
            ),
      ],
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen, vertical: AppSpacing.xs),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}
