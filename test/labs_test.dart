import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/features/labs/domain/lab.dart';

LabResult r(String name, String date, double? value, {String? unit = 'mg/dL', double? low, double? high}) =>
    LabResult(id: '$name$date', name: name, date: DateTime.parse(date), value: value, unit: unit, refLow: low, refHigh: high);

void main() {
  test('agrupa el mismo examen escrito distinto y ordena por fecha', () {
    final series = groupLabResults([
      r('GLUCOSA', '2026-10-03', 108),
      r('Glucosa', '2026-03-01', 92),
      r('Creatinina', '2026-01-10', 0.6),
    ]);
    expect(series, hasLength(2));
    expect(series.first.name, 'GLUCOSA'); // la más reciente primero
    expect(series.first.results.map((x) => x.value), [92, 108]);
    expect(series.first.lastChange, 16);
  });

  test('marca bajo, alto, en rango y sin rango', () {
    expect(r('a', '2026-01-01', 108, low: 70, high: 100).flag, LabFlag.high);
    expect(r('a', '2026-01-01', 60, low: 70, high: 100).flag, LabFlag.low);
    expect(r('a', '2026-01-01', 80, low: 70, high: 100).flag, LabFlag.normal);
    expect(r('a', '2026-01-01', 180, high: 200).flag, LabFlag.normal);
    expect(r('a', '2026-01-01', 80).flag, LabFlag.unknown);
  });

  test('solo grafica la unidad más usada', () {
    final s = LabSeries([
      r('Glucosa', '2026-01-01', 90),
      r('Glucosa', '2026-02-01', 5.1, unit: 'mmol/L'),
      r('Glucosa', '2026-03-01', 95, low: 70, high: 100),
    ]);
    expect(s.mainUnit, 'mg/dL');
    expect(s.plottable, hasLength(2));
    expect(s.otherUnitCount, 1);
    expect(s.referenceBand, (low: 70.0, high: 100.0));
  });

  test('clave y formato', () {
    expect(labKey('Triglicéridos '), 'trigliceridos');
    expect(labKey('Colesterol  HDL'), 'colesterol hdl');
    expect(formatNumber(0.62), '0,62');
    expect(formatNumber(265000), '265000');
  });

  group('resultado escrito a mano (Fase 2.2)', () {
    final now = DateTime(2026, 12, 7, 12);
    Map<String, Object?> form({String name = 'Glucosa', String value = '92', String unit = 'mg/dL',
            DateTime? date, String low = '', String high = ''}) =>
        {'name': name, 'value': value, 'unit': unit, 'date': date ?? DateTime(2026, 12, 1), 'refLow': low, 'refHigh': high};

    test('valor numérico con coma o punto, unidad y rango', () {
      final r = NewLabResult.fromForm(form(value: '5,4', unit: ' mmol/L ', low: '3.9', high: '5,5'), now: now).result!;
      expect(r.value, 5.4);
      expect(r.valueText, isNull);
      expect(r.unit, 'mmol/L');
      expect((r.refLow, r.refHigh), (3.9, 5.5));
    });

    test('valor cualitativo se guarda como texto; rango y unidad opcionales', () {
      final r = NewLabResult.fromForm(form(name: 'VIH', value: 'Negativo', unit: ''), now: now).result!;
      expect(r.value, isNull);
      expect(r.valueText, 'Negativo');
      expect(r.unit, isNull);
      expect(r.refLow, isNull);
    });

    test('valida campos obligatorios, rango y fecha', () {
      expect(NewLabResult.fromForm(form(name: ' '), now: now).error, contains('nombre'));
      expect(NewLabResult.fromForm(form(value: ''), now: now).error, contains('valor'));
      expect(NewLabResult.fromForm({...form(), 'date': null}, now: now).error, contains('fecha'));
      expect(NewLabResult.fromForm(form(date: DateTime(2026, 12, 9)), now: now).error, contains('futura'));
      expect(NewLabResult.fromForm(form(low: 'setenta'), now: now).error, contains('número'));
      expect(NewLabResult.fromForm(form(low: '100', high: '70'), now: now).error, contains('mayor'));
      expect(NewLabResult.fromForm(form(date: DateTime(2026, 12, 7)), now: now).error, isNull);
    });

    test('el formulario usa el patrón FieldSpec', () {
      expect(labFormFields.map((f) => f.key), ['name', 'value', 'unit', 'date', 'refLow', 'refHigh']);
      expect(labFormFields.where((f) => f.required).map((f) => f.key), ['name', 'value', 'date']);
    });
  });
}
