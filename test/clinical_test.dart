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
        ['allergies', 'medications', 'conditions', 'immunizations']);
    for (final t in RecordType.values) {
      expect(t.fields.map((f) => f.key), contains(t.titleKey));
      expect(t.fields.map((f) => f.key), contains(t.dateKey));
    }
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
