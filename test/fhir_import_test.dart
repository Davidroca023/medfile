import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/features/ai/domain/ai_proposal.dart';
import 'package:medfile/features/clinical/domain/clinical_record.dart';
import 'package:medfile/features/export/domain/fhir_bundle.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/integrations/domain/fhir_import.dart';
import 'package:medfile/features/symptoms/domain/symptom.dart';

// Solo datos ficticios.
Map<String, Object?> entry(Map<String, Object?> r) => {'resource': r};

void main() {
  group('parseFhirForImport', () {
    test('rechaza lo que no es FHIR', () {
      expect(() => parseFhirForImport({'hola': 1}), throwsA(isA<FhirImportException>()));
      expect(() => parseFhirForImport([1, 2]), throwsA(isA<FhirImportException>()));
    });

    test('convierte cada tipo y cuenta los omitidos', () {
      final r = parseFhirForImport({
        'resourceType': 'Bundle',
        'entry': [
          entry({
            'resourceType': 'Patient',
            'name': [
              {'given': ['Ana'], 'family': 'Ficticia'}
            ],
          }),
          entry({
            'resourceType': 'AllergyIntolerance',
            'code': {'text': 'Maní'},
            'reaction': [
              {'severity': 'severe', 'manifestation': [{'text': 'Urticaria'}]}
            ],
            'recordedDate': '2024-05-02T10:00:00Z',
          }),
          entry({
            'resourceType': 'MedicationRequest',
            'status': 'active',
            'medicationCodeableConcept': {
              'coding': [{'system': 'http://www.whocc.no/atc', 'code': 'R03AC02', 'display': 'Salbutamol'}]
            },
            'dosageInstruction': [{'text': '2 inhalaciones'}],
            'authoredOn': '2024-02',
          }),
          entry({
            'resourceType': 'Condition',
            'code': {
              'text': 'Asma',
              'coding': [{'system': 'http://hl7.org/fhir/sid/icd-10', 'code': 'J45.9'}]
            },
            'clinicalStatus': {'coding': [{'code': 'active'}]},
          }),
          entry({
            'resourceType': 'Immunization',
            'status': 'completed',
            'vaccineCode': {'text': 'Triple viral'},
            'occurrenceDateTime': '2017-03-10',
            'protocolApplied': [{'doseNumberPositiveInt': 1}],
          }),
          entry({
            'resourceType': 'Immunization',
            'status': 'not-done',
            'vaccineCode': {'text': 'Influenza'},
          }),
          entry({
            'resourceType': 'Observation',
            'category': [{'coding': [{'code': 'laboratory'}]}],
            'code': {'text': 'Hemoglobina'},
            'valueQuantity': {'value': 13.2, 'unit': 'g/dL'},
            'referenceRange': [{'low': {'value': 12}, 'high': {'value': 16}}],
            'effectiveDateTime': '2026-01-15',
          }),
          entry({
            'resourceType': 'Observation',
            'category': [{'coding': [{'code': 'vital-signs'}]}],
            'code': {'text': 'Peso'},
            'valueQuantity': {'value': 30},
          }),
          entry({'resourceType': 'Encounter'}),
        ],
      });
      expect(r.patientName, 'Ana Ficticia');
      expect(r.items.map((i) => i.type), [
        ProposalType.allergy,
        ProposalType.medication,
        ProposalType.condition,
        ProposalType.immunization,
        ProposalType.labResult,
      ]);
      expect(r.items[0].values, {'substance': 'Maní', 'reaction': 'Urticaria', 'severity': 'severe', 'notedAt': '2024-05-02'});
      expect(r.items[1].values, {'name': 'Salbutamol', 'atc': 'R03AC02', 'dose': '2 inhalaciones', 'startDate': '2024-02-01', 'active': true});
      expect(r.items[2].values, {'name': 'Asma', 'icd10': 'J45.9', 'status': 'active'});
      expect(r.items[3].values, {'vaccine': 'Triple viral', 'date': '2017-03-10', 'doseNumber': '1'});
      expect(r.items[4].values,
          {'name': 'Hemoglobina', 'value': 13.2, 'unit': 'g/dL', 'refLow': 12, 'refHigh': 16, 'date': '2026-01-15'});
      expect(r.skipped, {'Immunization': 1, 'Observation': 1, 'Encounter': 1});
    });

    test('un recurso suelto también se importa', () {
      final r = parseFhirForImport({'resourceType': 'Condition', 'code': {'text': 'Rinitis'}});
      expect(r.items.single.values, {'name': 'Rinitis'});
    });

    test('limita la cantidad de datos', () {
      expect(
        () => parseFhirForImport({
          'resourceType': 'Bundle',
          'entry': [
            for (var i = 0; i <= maxImportItems; i++)
              entry({'resourceType': 'Condition', 'code': {'text': 'D$i'}}),
          ],
        }),
        throwsA(isA<FhirImportException>()),
      );
    });

    test('lo que MedFile exporta se puede volver a importar', () {
      const person = PersonSummary(personId: 'p1', fullName: 'Ana Ficticia', birthDate: '2016-03-10');
      var n = 0;
      final bundle = buildFhirBundle(
        person: person,
        now: DateTime.utc(2026, 12, 2),
        newId: () => 'id-${n++}',
        records: {
          RecordType.medication: [
            const ClinicalRecord(id: 'm', type: RecordType.medication, values: {'name': 'Salbutamol', 'atc': 'r03ac02', 'active': true}),
          ],
          RecordType.condition: [
            const ClinicalRecord(id: 'c', type: RecordType.condition, values: {'name': 'Asma', 'icd10': 'J45.9', 'status': 'active'}),
          ],
        },
        measurements: const [],
        labs: const [],
        documents: const [],
        symptoms: [
          Symptom(id: 's1', description: 'Tos', severity: Severity.moderate, onset: DateTime(2026, 11, 1)),
        ],
      );
      final r = parseFhirForImport(bundle);
      expect(r.patientName, 'Ana Ficticia');
      expect(r.items.map((i) => i.values['name']), ['Salbutamol', 'Asma']);
      expect(r.items.first.values['atc'], 'R03AC02');
      expect(r.items.last.values['icd10'], 'J45.9');
      // Los síntomas exportados (Observation survey) no se importan como laboratorio.
      expect(r.skipped['Observation'], 1);
    });
  });
}
