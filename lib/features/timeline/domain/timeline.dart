// Línea de tiempo (Fase 2.3): une documentos, registros clínicos y medidas por fecha.
import '../../clinical/domain/clinical_record.dart';
import '../../documents/domain/medical_document.dart';
import '../../growth/domain/growth.dart';
import '../../symptoms/domain/symptom.dart';

enum TimelineKind { document, allergy, medication, condition, immunization, measurement, symptom }

extension TimelineKindLabel on TimelineKind {
  String get label => switch (this) {
        TimelineKind.document => 'Documentos',
        TimelineKind.allergy => 'Alergias',
        TimelineKind.medication => 'Medicamentos',
        TimelineKind.condition => 'Diagnósticos',
        TimelineKind.immunization => 'Vacunas',
        TimelineKind.measurement => 'Medidas',
        TimelineKind.symptom => 'Síntomas',
      };
}

TimelineKind kindOf(RecordType t) => switch (t) {
      RecordType.allergy => TimelineKind.allergy,
      RecordType.medication => TimelineKind.medication,
      RecordType.condition => TimelineKind.condition,
      RecordType.immunization => TimelineKind.immunization,
      RecordType.familyHistory => TimelineKind.condition, // no tiene fecha: no aparece
    };

class TimelineEntry {
  const TimelineEntry({
    required this.date,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.route,
  });

  final DateTime date;
  final TimelineKind kind;
  final String title;
  final String subtitle;

  /// Ruta de la app para abrir el elemento.
  final String route;
}

/// Construye la línea de tiempo, más reciente primero. Los registros sin fecha
/// y los documentos en la papelera no se incluyen.
List<TimelineEntry> buildTimeline({
  required String personId,
  List<MedicalDocument> documents = const [],
  List<ClinicalRecord> records = const [],
  List<Measurement> measurements = const [],
  List<Symptom> symptoms = const [],
  Set<TimelineKind>? only,
}) {
  final base = '/persona/$personId';
  final out = <TimelineEntry>[
    for (final d in documents)
      if (!d.isDeleted && d.status == DocumentStatus.ready)
        TimelineEntry(
          date: d.examDate,
          kind: TimelineKind.document,
          title: d.title,
          subtitle: [d.categoryInfo.label, if (d.institution != null) d.institution!].join(' · '),
          route: '$base/documentos/${d.id}',
        ),
    for (final r in records)
      if (r.date != null)
        TimelineEntry(
          date: r.date!,
          kind: kindOf(r.type),
          title: '${r.type.singular}: ${r.title}',
          subtitle: r.subtitle,
          route: '$base/registros/${r.type.name}/${r.id}',
        ),
    for (final s in symptoms)
      TimelineEntry(
        date: s.onset,
        kind: TimelineKind.symptom,
        title: 'Síntoma: ${s.description.isEmpty ? 'nota de voz' : s.description}',
        subtitle: [s.severity.label, if (s.audioPath != null) 'con nota de voz'].join(' · '),
        route: '$base/sintomas',
      ),
    // Las medidas del mismo día se agrupan en una sola entrada.
    for (final e in _groupByDay(measurements).entries)
      TimelineEntry(
        date: e.value.first.date,
        kind: TimelineKind.measurement,
        title: 'Medidas',
        subtitle: e.value.map((m) => '${m.indicator.label} ${m.value.toStringAsFixed(1)} ${m.indicator.unit}').join(' · '),
        route: '$base/crecimiento',
      ),
  ];
  out.sort((a, b) => b.date.compareTo(a.date));
  return only == null ? out : out.where((e) => only.contains(e.kind)).toList();
}

Map<String, List<Measurement>> _groupByDay(List<Measurement> ms) {
  final map = <String, List<Measurement>>{};
  for (final m in ms) {
    map.putIfAbsent('${m.date.year}-${m.date.month}-${m.date.day}', () => []).add(m);
  }
  return map;
}

const _months = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre'];

/// Encabezado de grupo: "marzo de 2026".
String monthHeader(DateTime d) => '${_months[d.month - 1]} de ${d.year}';
