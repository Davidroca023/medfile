import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/clinical/domain/clinical_record.dart';

void main() {
  group('validateRecord', () {
    test('exige los campos obligatorios', () {
      expect(validateRecord(RecordType.allergy, {'substance': '  '}), 'Falta: Sustancia o alimento.');
      expect(validateRecord(RecordType.allergy, {'substance': 'Maní'}), isNull);
      expect(validateRecord(RecordType.immunization, {'vaccine': 'Triple viral'}),
          'Falta: Fecha de aplicación.');
    });

    test('"Hasta" no puede ser anterior a "Desde"', () {
      expect(
        validateRecord(RecordType.medication, {
          'name': 'Acetaminofén',
          'startDate': DateTime(2026, 5, 10),
          'endDate': DateTime(2026, 5, 1),
        }),
        isNotNull,
      );
    });
  });

  test('cada tipo usa su propia subcolección y su campo de fecha', () {
    expect(RecordType.values.map((t) => t.collection),
        ['allergies', 'medications', 'conditions', 'immunizations', 'familyHistory']);
    for (final t in RecordType.values) {
      expect(t.fields.map((f) => f.key), contains(t.titleKey));
      // Los antecedentes familiares no tienen fecha (no van a la línea de tiempo).
      if (t != RecordType.familyHistory) expect(t.fields.map((f) => f.key), contains(t.dateKey));
    }
  });

  test('antecedente familiar: pariente obligatorio y subtítulo legible', () {
    expect(validateRecord(RecordType.familyHistory, {'condition': 'Diabetes'}), 'Falta: Pariente.');
    const r = ClinicalRecord(id: 'f', type: RecordType.familyHistory,
        values: {'relative': 'paternal_grandfather', 'condition': 'Diabetes tipo 2', 'ageAtOnset': '50 años'});
    expect(r.title, 'Diabetes tipo 2');
    expect(r.subtitle, 'Abuelo paterno · 50 años');
  });

  test('el subtítulo muestra los datos clave en español', () {
    final r = ClinicalRecord(
      id: '1',
      type: RecordType.allergy,
      values: const {'substance': 'Penicilina', 'reaction': 'Ronchas', 'severity': 'severe'},
    );
    expect(r.title, 'Penicilina');
    expect(r.subtitle, 'Ronchas · Grave');
  });
}
