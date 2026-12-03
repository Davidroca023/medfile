import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/features/clinical/domain/clinical_record.dart';
import 'package:medfile/features/documents/domain/medical_document.dart';
import 'package:medfile/features/export/domain/fhir_bundle.dart';
import 'package:medfile/features/growth/domain/growth.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/labs/domain/lab.dart';

MedicalDocument doc(String id, String category, {DateTime? deletedAt}) => MedicalDocument(
      id: id,
      personId: 'p1',
      title: 'Documento $id',
      category: category,
      examDate: DateTime(2026, 5, 1),
      status: DocumentStatus.values.first,
      files: const [],
      deletedAt: deletedAt,
    );

void main() {
  const person = PersonSummary(personId: 'p1', fullName: 'Ana Ficticia', birthDate: '2016-03-10', sexAtBirth: 'female');

  Map<String, Object?> build() {
    var n = 0;
    return buildFhirBundle(
      person: person,
      now: DateTime.utc(2026, 12, 2),
      newId: () => 'id-${n++}',
      records: {
        RecordType.allergy: [
          const ClinicalRecord(id: 'a', type: RecordType.allergy, values: {'substance': 'Maní', 'severity': 'severe'}),
        ],
        RecordType.medication: [
          ClinicalRecord(id: 'm', type: RecordType.medication,
              values: {'name': 'Salbutamol', 'dose': '2 puff', 'active': true, 'startDate': DateTime(2024, 2, 1)}),
        ],
        RecordType.condition: [
          const ClinicalRecord(id: 'c', type: RecordType.condition, values: {'name': 'Asma', 'icd10': 'J45.9', 'status': 'active'}),
        ],
        RecordType.immunization: [
          ClinicalRecord(id: 'i', type: RecordType.immunization,
              values: {'vaccine': 'Triple viral', 'date': DateTime(2017, 3, 10), 'doseNumber': '1.ª'}),
        ],
        RecordType.familyHistory: [
          const ClinicalRecord(id: 'f', type: RecordType.familyHistory,
              values: {'relative': 'maternal_grandmother', 'condition': 'Diabetes tipo 2', 'ageAtOnset': '50 años'}),
        ],
      },
      measurements: [
        Measurement(id: 'w', indicator: GrowthIndicator.weight, value: 30, date: DateTime(2026, 6, 1)),
        Measurement(id: 'h', indicator: GrowthIndicator.height, value: 130, date: DateTime(2026, 6, 1)),
      ],
      labs: groupLabResults([
        LabResult(id: 'l', name: 'Glucosa', date: DateTime(2026, 10, 3), value: 108, unit: 'mg/dL', refLow: 70, refHigh: 100),
      ]),
      documents: [doc('1', 'laboratorio'), doc('2', 'patologia_genetica'), doc('3', 'consulta', deletedAt: DateTime(2026, 11))],
    );
  }

  List<Map<String, Object?>> resources(Map<String, Object?> b, [String? type]) => [
        for (final e in b['entry']! as List)
          if (type == null || (e as Map)['resource']['resourceType'] == type) (e as Map)['resource'] as Map<String, Object?>,
      ];

  test('arma un Bundle collection con la persona y cada registro referenciándola', () {
    final b = build();
    expect(b['resourceType'], 'Bundle');
    expect(b['type'], 'collection');
    final patient = resources(b, 'Patient').single;
    expect(patient['gender'], 'female');
    expect(patient['birthDate'], '2016-03-10');
    final ref = 'urn:uuid:${patient['id']}';
    for (final r in resources(b).where((r) => r['resourceType'] != 'Patient')) {
      final subject = (r['subject'] ?? r['patient']) as Map;
      expect(subject['reference'], ref, reason: '${r['resourceType']} sin referencia a la persona');
    }
    // Cada fullUrl coincide con el id del recurso.
    for (final e in b['entry']! as List) {
      expect((e as Map)['fullUrl'], 'urn:uuid:${e['resource']['id']}');
    }
  });

  test('traduce cada tipo de registro al recurso FHIR correcto', () {
    final b = build();
    final allergy = resources(b, 'AllergyIntolerance').single;
    expect(allergy['code'], {'text': 'Maní'});
    expect((allergy['reaction'] as List).single, containsPair('severity', 'severe'));
    expect(resources(b, 'MedicationStatement').single['status'], 'active');
    final condition = resources(b, 'Condition').single;
    expect(((condition['code'] as Map)['coding'] as List).single, {'system': 'http://hl7.org/fhir/sid/icd-10', 'code': 'J45.9'});
    expect(resources(b, 'Immunization').single['occurrenceDateTime'], '2017-03-10');
    final family = resources(b, 'FamilyMemberHistory').single;
    expect(((family['relationship'] as Map)['coding'] as List).single['code'], 'MGRMTH');

    final loinc = [
      for (final o in resources(b, 'Observation'))
        if (((o['code'] as Map)['coding'] as List?)?.single['code'] case final String c) c,
    ];
    expect(loinc, containsAll(['29463-7', '8302-2', '39156-5'])); // peso, talla e IMC calculado
    final glucose = resources(b, 'Observation').firstWhere((o) => (o['code'] as Map)['text'] == 'Glucosa');
    expect(glucose['valueQuantity'], {'value': 108.0, 'unit': 'mg/dL'});
    expect(((glucose['interpretation'] as List).single['coding'] as List).single['code'], 'H');
  });

  test('excluye documentos sensibles y de la papelera, y no incluye archivos', () {
    final docs = resources(build(), 'DocumentReference');
    expect(docs.map((d) => d['description']), ['Documento 1']);
    expect(jsonEncode(docs), isNot(contains('storagePath')));
  });

  test('es JSON válido y los UUID tienen formato v4', () {
    expect(() => jsonEncode(build()), returnsNormally);
    expect(randomUuid(), matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });
}
