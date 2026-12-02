import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/growth/domain/growth.dart';

LmsTable load(String name) => LmsTable([
      for (final j in jsonDecode(File('assets/who/$name.json').readAsStringSync()) as List)
        LmsPoint.fromJson(j as Map<String, dynamic>)
    ]);

void main() {
  test('las tablas de la OMS cubren los rangos esperados', () {
    expect(load('weight_m').minMonths, 0);
    expect(load('weight_m').maxMonths, 120);
    expect(load('height_f').maxMonths, 228);
    expect(load('head_f').maxMonths, 60);
    expect(load('bmi_m').minMonths, 61);
  });

  test('la mediana de la OMS tiene puntaje z 0 y percentil 50', () {
    final p = load('weight_m').at(0)!; // niño al nacer: mediana 3,3464 kg
    expect(p.m, closeTo(3.3464, 1e-4));
    expect(zScore(p, 3.3464), closeTo(0, 1e-6));
    expect(percentile(0), closeTo(50, 1e-6));
  });

  test('valor a +2 DE vuelve a dar z = 2 (ida y vuelta LMS)', () {
    final p = load('height_f').at(120)!; // niña de 10 años
    expect(zScore(p, p.valueAt(2)), closeTo(2, 1e-6));
    expect(percentile(2), closeTo(97.72, 0.01));
  });

  test('interpola entre meses', () {
    final t = load('weight_f');
    final mid = t.at(12.5)!;
    expect(mid.m, greaterThan(t.at(12)!.m));
    expect(mid.m, lessThan(t.at(13)!.m));
    expect(t.at(121), isNull);
  });

  test('ajuste de colas de la OMS para peso: más allá de +3 DE crece de forma lineal', () {
    final p = load('weight_m').at(24)!;
    final sd3 = p.valueAt(3), sd2 = p.valueAt(2);
    expect(zScore(p, sd3 + (sd3 - sd2), adjustTails: true), closeTo(4, 1e-6));
  });

  test('IMC solo con peso y talla del mismo día', () {
    final d = DateTime(2026, 3, 1);
    final bmi = deriveBmi([
      Measurement(id: 'w', indicator: GrowthIndicator.weight, value: 30, date: d),
      Measurement(id: 'h', indicator: GrowthIndicator.height, value: 130, date: d),
      Measurement(id: 'h2', indicator: GrowthIndicator.height, value: 131, date: DateTime(2026, 4, 1)),
    ]);
    expect(bmi, hasLength(1));
    expect(bmi.single.value, closeTo(30 / (1.3 * 1.3), 1e-9));
  });

  test('edad en meses', () {
    expect(ageInMonths(DateTime(2016, 8, 15), DateTime(2026, 8, 15)), closeTo(120, 0.1));
  });
}
