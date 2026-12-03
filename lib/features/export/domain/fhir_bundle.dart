// Exportar la historia en FHIR R4 (Fase 5.5, D21). Puro: arma un Bundle "collection" en JSON
// a partir de los mismos datos del PDF. Diagnósticos, medicamentos y vacunas van como texto
// (así los guardamos); crecimiento con códigos LOINC; CIE-10 cuando la familia lo anotó.
// Los documentos de sensibilidad alta se excluyen (invariante 7) y de los demás va solo la ficha.
import 'dart:math';

import '../../clinical/domain/clinical_record.dart';
import '../../documents/domain/document_catalog.dart';
import '../../documents/domain/medical_document.dart';
import '../../growth/domain/growth.dart';
import '../../household/domain/household.dart';
import '../../labs/domain/lab.dart';
import '../../symptoms/domain/symptom.dart';

typedef Json = Map<String, Object?>;

const _loinc = 'http://loinc.org';
const _icd10 = 'http://hl7.org/fhir/sid/icd-10';

/// Sistema ATC de la OMS (terminología oficial de HL7 FHIR).
const atcSystem = 'http://www.whocc.no/atc';

/// Tipo de documento → código HL7 v2-0203 (D25). Los de HL7 Colombia Core llegan con 6.2.
const idTypeV2 = {
  IdType.RC: 'BCT',
  IdType.TI: 'NI',
  IdType.CC: 'NI',
  IdType.CE: 'PRC',
  IdType.PA: 'PPN',
  IdType.PPT: 'PRC',
};

/// LOINC y unidad UCUM de cada indicador de crecimiento.
const growthLoinc = {
  GrowthIndicator.weight: ('29463-7', 'Peso corporal', 'kg'),
  GrowthIndicator.height: ('8302-2', 'Talla', 'cm'),
  GrowthIndicator.head: ('9843-4', 'Perímetro cefálico', 'cm'),
  GrowthIndicator.bmi: ('39156-5', 'Índice de masa corporal', 'kg/m2'),
};

/// Parentesco en el vocabulario HL7 v3 RoleCode.
const relativeCodes = {
  'paternal_grandfather': 'PGRFTH',
  'paternal_grandmother': 'PGRMTH',
  'maternal_grandfather': 'MGRFTH',
  'maternal_grandmother': 'MGRMTH',
  'father': 'FTH',
  'mother': 'MTH',
  'sibling': 'SIB',
  'paternal_uncle_aunt': 'EXT',
  'maternal_uncle_aunt': 'EXT',
  'other': 'FAMMEMB',
};

String fhirDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// UUID v4 aleatorio para los fullUrl del Bundle.
String randomUuid([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

Json buildFhirBundle({
  required PersonSummary person,
  required Map<RecordType, List<ClinicalRecord>> records,
  required List<Measurement> measurements,
  required List<LabSeries> labs,
  required List<MedicalDocument> documents,
  List<Symptom> symptoms = const [],
  DateTime? now,
  String Function()? newId,
}) {
  final id = newId ?? randomUuid;
  final entries = <Json>[];
  Json add(Json resource) {
    final rid = id();
    entries.add({
      'fullUrl': 'urn:uuid:$rid',
      'resource': {'resourceType': resource['resourceType'], 'id': rid, ...resource},
    });
    return resource;
  }

  String? str(Object? v) {
    final s = (v as String?)?.trim();
    return s == null || s.isEmpty ? null : s;
  }

  String? date(Object? v) => v is DateTime ? fhirDate(v) : null;
  Json concept(String text, {String? icd10}) => {
    if (str(icd10) case final code?)
      'coding': [
        {'system': _icd10, 'code': code},
      ],
    'text': text,
  };

  // Paciente.
  final patientId = id();
  entries.add({
    'fullUrl': 'urn:uuid:$patientId',
    'resource': {
      'resourceType': 'Patient',
      'id': patientId,
      if (person.idDocument case final d?)
        'identifier': [
          {
            'use': 'official',
            'type': {
              'coding': [
                {'system': 'http://terminology.hl7.org/CodeSystem/v2-0203', 'code': idTypeV2[d.type]},
              ],
              'text': d.type.label,
            },
            'value': d.number,
          },
        ],
      'name': [
        {'text': person.fullName},
      ],
      if (const {'female', 'male', 'other'}.contains(person.sexAtBirth)) 'gender': person.sexAtBirth,
      if (DateTime.tryParse(person.birthDate) case final b?) 'birthDate': fhirDate(b),
    },
  });
  final patient = {'reference': 'urn:uuid:$patientId', 'display': person.fullName};

  for (final r in records[RecordType.allergy] ?? const <ClinicalRecord>[]) {
    final reaction = str(r.values['reaction']);
    final severity = r.values['severity'] as String?;
    add({
      'resourceType': 'AllergyIntolerance',
      'patient': patient,
      'code': {'text': str(r.values['substance']) ?? 'Sin nombre'},
      'onsetDateTime': ?date(r.values['notedAt']),
      if (reaction != null || severity != null)
        'reaction': [
          {
            'manifestation': [
              {'text': reaction ?? 'No especificada'},
            ],
            if (const {'mild', 'moderate', 'severe'}.contains(severity)) 'severity': severity,
          },
        ],
      if (str(r.values['notes']) case final n?)
        'note': [
          {'text': n},
        ],
    });
  }

  for (final r in records[RecordType.medication] ?? const <ClinicalRecord>[]) {
    final active = r.values['active'] == true;
    final dosage = [str(r.values['dose']), str(r.values['frequency'])].whereType<String>().join(', ');
    final start = date(r.values['startDate']), end = date(r.values['endDate']);
    add({
      'resourceType': 'MedicationStatement',
      'status': active ? 'active' : (end != null ? 'completed' : 'unknown'),
      'medicationCodeableConcept': {
        if (str(r.values['atc']) case final atc?)
          'coding': [
            {'system': atcSystem, 'code': atc.toUpperCase()},
          ],
        'text': str(r.values['name']) ?? 'Sin nombre',
      },
      'subject': patient,
      if (start != null || end != null) 'effectivePeriod': {'start': ?start, if (!active) 'end': ?end},
      if (dosage.isNotEmpty)
        'dosage': [
          {'text': dosage},
        ],
      if (str(r.values['notes']) case final n?)
        'note': [
          {'text': n},
        ],
    });
  }

  for (final r in records[RecordType.condition] ?? const <ClinicalRecord>[]) {
    final status = r.values['status'] as String?;
    add({
      'resourceType': 'Condition',
      if (const {'active', 'resolved'}.contains(status))
        'clinicalStatus': {
          'coding': [
            {'system': 'http://terminology.hl7.org/CodeSystem/condition-clinical', 'code': status},
          ],
        },
      'code': concept(str(r.values['name']) ?? 'Sin nombre', icd10: r.values['icd10'] as String?),
      'subject': patient,
      'onsetDateTime': ?date(r.values['onsetDate']),
      if (str(r.values['notes']) case final n?)
        'note': [
          {'text': n},
        ],
    });
  }

  for (final r in records[RecordType.immunization] ?? const <ClinicalRecord>[]) {
    final d = date(r.values['date']);
    add({
      'resourceType': 'Immunization',
      'status': 'completed',
      'vaccineCode': {'text': str(r.values['vaccine']) ?? 'Sin nombre'},
      'patient': patient,
      if (d != null) 'occurrenceDateTime': d else 'occurrenceString': 'Fecha desconocida',
      'lotNumber': ?str(r.values['lot']),
      if (str(r.values['doseNumber']) case final dose?)
        'protocolApplied': [
          {'doseNumberString': dose},
        ],
      if (str(r.values['notes']) case final n?)
        'note': [
          {'text': n},
        ],
    });
  }

  for (final r in records[RecordType.familyHistory] ?? const <ClinicalRecord>[]) {
    final rel = r.values['relative'] as String?;
    add({
      'resourceType': 'FamilyMemberHistory',
      'status': 'completed',
      'patient': patient,
      'relationship': {
        'coding': [
          {'system': 'http://terminology.hl7.org/CodeSystem/v3-RoleCode', 'code': relativeCodes[rel] ?? 'FAMMEMB'},
        ],
        'text': familyRelatives[rel] ?? 'Pariente',
      },
      'condition': [
        {
          'code': concept(str(r.values['condition']) ?? 'Sin nombre', icd10: r.values['icd10'] as String?),
          'onsetString': ?str(r.values['ageAtOnset']),
        },
      ],
    });
  }

  for (final m in [...measurements, ...deriveBmi(measurements)]) {
    final (code, display, unit) = growthLoinc[m.indicator]!;
    add({
      'resourceType': 'Observation',
      'status': 'final',
      'category': [_category('vital-signs')],
      'code': {
        'coding': [
          {'system': _loinc, 'code': code, 'display': display},
        ],
        'text': display,
      },
      'subject': patient,
      'effectiveDateTime': fhirDate(m.date),
      'valueQuantity': {
        'value': double.parse(m.value.toStringAsFixed(2)),
        'unit': unit,
        'system': 'http://unitsofmeasure.org',
        'code': unit,
      },
    });
  }

  for (final series in labs) {
    for (final l in series.results) {
      final unit = str(l.unit);
      Json qty(double v) => {'value': v, 'unit': ?unit};
      const interp = {LabFlag.low: 'L', LabFlag.normal: 'N', LabFlag.high: 'H'};
      add({
        'resourceType': 'Observation',
        'status': 'final',
        'category': [_category('laboratory')],
        'code': {'text': l.name},
        'subject': patient,
        'effectiveDateTime': fhirDate(l.date),
        if (l.value != null) 'valueQuantity': qty(l.value!) else 'valueString': ?str(l.valueText),
        if (interp[l.flag] case final code?)
          'interpretation': [
            {
              'coding': [
                {'system': 'http://terminology.hl7.org/CodeSystem/v3-ObservationInterpretation', 'code': code},
              ],
              'text': l.flag.label,
            },
          ],
        if (l.refLow != null || l.refHigh != null || str(l.refText) != null)
          'referenceRange': [
            {
              if (l.refLow != null) 'low': qty(l.refLow!),
              if (l.refHigh != null) 'high': qty(l.refHigh!),
              'text': ?str(l.refText),
            },
          ],
      });
    }
  }

  for (final d in documents.where((d) => !d.isDeleted && d.categoryInfo.sensitivity != Sensitivity.high)) {
    add({
      'resourceType': 'DocumentReference',
      'status': 'current',
      'type': {'text': d.subtype ?? d.categoryInfo.label},
      'subject': patient,
      'date': DateTime.utc(d.examDate.year, d.examDate.month, d.examDate.day, 12).toIso8601String(),
      if (str(d.institution) case final inst?)
        'author': [
          {'display': inst},
        ],
      'description': d.title,
      // Solo la ficha: el archivo no sale del teléfono en esta exportación.
      'content': [
        {
          'attachment': {'title': d.title, if (d.files.isNotEmpty) 'contentType': d.files.first.mimeType},
        },
      ],
    });
  }

  // Síntomas reportados por la familia (D26). La nota de voz no sale en este archivo.
  for (final s in symptoms) {
    add({
      'resourceType': 'Observation',
      'status': 'final',
      'category': [
        {..._category('survey'), 'text': 'Síntoma reportado por la familia'},
      ],
      'code': {'text': str(s.description) ?? 'Síntoma (nota de voz)'},
      'subject': patient,
      'effectivePeriod': {'start': fhirDate(s.onset), if (s.endDate case final e?) 'end': fhirDate(e)},
      'valueString': 'Intensidad: ${s.severity.label}',
    });
  }

  return {
    'resourceType': 'Bundle',
    'id': id(),
    'meta': {'lastUpdated': (now ?? DateTime.now()).toUtc().toIso8601String()},
    'type': 'collection',
    'timestamp': (now ?? DateTime.now()).toUtc().toIso8601String(),
    'entry': entries,
  };
}

Json _category(String code) => {
  'coding': [
    {'system': 'http://terminology.hl7.org/CodeSystem/observation-category', 'code': code},
  ],
};
