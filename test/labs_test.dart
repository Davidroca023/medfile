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
}
