// Resumen de la historia de una persona para exportar en PDF (Fase 5.1).
// Puro: arma secciones con texto a partir de los datos; el PDF se dibuja en presentation.
import '../../clinical/domain/clinical_record.dart';
import '../../documents/domain/document_catalog.dart';
import '../../documents/domain/medical_document.dart';
import '../../growth/domain/growth.dart';
import '../../household/domain/household.dart';
import '../../labs/domain/lab.dart';

class ReportSection {
  const ReportSection(this.title, this.headers, this.rows, {this.empty = 'Sin registros.', this.note});

  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final String empty;
  final String? note;
}

class HistoryReport {
  const HistoryReport({required this.personName, required this.generatedAt, required this.sections});

  final String personName;
  final DateTime generatedAt;
  final List<ReportSection> sections;
}

String fmtDate(DateTime? d) => d == null
    ? '—'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String ageLabel(DateTime birth, DateTime at) {
  var years = at.year - birth.year;
  var months = at.month - birth.month;
  if (at.day < birth.day) months--;
  if (months < 0) {
    years--;
    months += 12;
  }
  if (years <= 0) return '$months meses';
  return years < 5 && months > 0 ? '$years años y $months meses' : '$years años';
}

HistoryReport buildHistoryReport({
  required PersonSummary person,
  required Map<RecordType, List<ClinicalRecord>> records,
  required List<Measurement> measurements,
  required List<LabSeries> labs,
  required List<MedicalDocument> documents,
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final birth = DateTime.tryParse(person.birthDate);
  String choice(RecordType t, String key, Object? v) =>
      t.fields.firstWhere((f) => f.key == key).choices[v] ?? '';
  String s(Object? v) => v is DateTime ? fmtDate(v) : (v as String?)?.trim() ?? '';
  List<ClinicalRecord> of(RecordType t) {
    final list = [...?records[t]];
    list.sort((a, b) => (b.date ?? DateTime(1900)).compareTo(a.date ?? DateTime(1900)));
    return list;
  }

  const sexes = {'female': 'Femenino', 'male': 'Masculino', 'other': 'Otro'};

  final meds = of(RecordType.medication)
    ..sort((a, b) => (b.values['active'] == true ? 1 : 0) - (a.values['active'] == true ? 1 : 0));

  // Crecimiento: las 10 fechas más recientes, una fila por fecha.
  final byDate = <DateTime, Map<GrowthIndicator, double>>{};
  for (final m in [...measurements, ...deriveBmi(measurements)]) {
    final d = DateTime(m.date.year, m.date.month, m.date.day);
    (byDate[d] ??= {})[m.indicator] = m.value;
  }
  final growthDates = byDate.keys.toList()..sort((a, b) => b.compareTo(a));

  final visibleDocs = documents.where((d) => !d.isDeleted).toList()
    ..sort((a, b) => b.examDate.compareTo(a.examDate));
  final sensitive = visibleDocs.where((d) => d.categoryInfo.sensitivity == Sensitivity.high).length;

  return HistoryReport(
    personName: person.fullName,
    generatedAt: at,
    sections: [
      ReportSection('Datos de la persona', const ['Dato', 'Valor'], [
        ['Nombre', person.fullName],
        ['Fecha de nacimiento', birth == null ? person.birthDate : fmtDate(birth)],
        if (birth != null) ['Edad', ageLabel(birth, at)],
        if (sexes[person.sexAtBirth] case final sex?) ['Sexo al nacer', sex],
      ]),
      ReportSection('Alergias', const ['Sustancia', 'Reacción', 'Severidad', 'Detectada'], [
        for (final r in of(RecordType.allergy))
          [s(r.values['substance']), s(r.values['reaction']), choice(r.type, 'severity', r.values['severity']), s(r.values['notedAt'])],
      ], empty: 'Sin alergias registradas.'),
      ReportSection('Medicamentos', const ['Medicamento', 'Dosis', 'Frecuencia', 'Desde', 'Estado'], [
        for (final r in meds)
          [
            s(r.values['name']),
            s(r.values['dose']),
            s(r.values['frequency']),
            s(r.values['startDate']),
            r.values['active'] == true ? 'En curso' : (r.values['endDate'] == null ? '' : 'Hasta ${s(r.values['endDate'])}'),
          ],
      ]),
      ReportSection('Diagnósticos', const ['Diagnóstico', 'CIE-10', 'Fecha', 'Estado'], [
        for (final r in of(RecordType.condition))
          [s(r.values['name']), s(r.values['icd10']), s(r.values['onsetDate']), choice(r.type, 'status', r.values['status'])],
      ]),
      ReportSection('Vacunas', const ['Vacuna', 'Dosis', 'Fecha', 'Lote'], [
        for (final r in of(RecordType.immunization))
          [s(r.values['vaccine']), s(r.values['doseNumber']), s(r.values['date']), s(r.values['lot'])],
      ]),
      ReportSection('Antecedentes familiares', const ['Pariente', 'Condición', 'CIE-10', 'Edad de aparición'], [
        for (final r in of(RecordType.familyHistory))
          [choice(r.type, 'relative', r.values['relative']), s(r.values['condition']), s(r.values['icd10']), s(r.values['ageAtOnset'])],
      ]),
      ReportSection('Crecimiento', [
        'Fecha',
        for (final i in GrowthIndicator.values) '${i.label} (${i.unit})',
      ], [
        for (final d in growthDates.take(10))
          [
            fmtDate(d),
            for (final i in GrowthIndicator.values) byDate[d]![i] == null ? '' : byDate[d]![i]!.toStringAsFixed(1).replaceAll('.', ','),
          ],
      ], note: growthDates.length > 10 ? 'Se muestran las 10 fechas más recientes de ${growthDates.length}.' : null),
      ReportSection('Laboratorio (último resultado de cada examen)', const ['Examen', 'Resultado', 'Referencia', 'Fecha', ''], [
        for (final l in labs)
          [l.name, l.latest.valueLabel, l.latest.rangeLabel ?? '', fmtDate(l.latest.date), l.latest.flag == LabFlag.unknown ? '' : l.latest.flag.label],
      ]),
      ReportSection('Documentos', const ['Fecha', 'Tipo', 'Título', 'Institución'], [
        for (final d in visibleDocs.where((d) => d.categoryInfo.sensitivity != Sensitivity.high))
          [fmtDate(d.examDate), d.subtype ?? d.categoryInfo.label, d.title, d.institution ?? ''],
      ], note: sensitive == 0 ? null : '$sensitive documento(s) sensible(s) no se incluyen en este resumen.'),
    ],
  );
}

/// Las fuentes estándar del PDF solo tienen caracteres latinos: cambia los que no estén.
String pdfSafe(String s) => s
    .replaceAll('–', '-')
    .replaceAll('—', '-')
    .replaceAll('≥', '>=')
    .replaceAll('≤', '<=')
    .replaceAll('“', '"')
    .replaceAll('”', '"')
    .replaceAll('’', "'")
    .replaceAll(RegExp(r'[^\x00-\xFF]'), '?');
