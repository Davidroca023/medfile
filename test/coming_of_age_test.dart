import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/features/household/domain/coming_of_age.dart';
import 'package:medfile/features/household/domain/household.dart';

PersonSummary p(String birth, {String lifecycle = 'transition_pending'}) =>
    PersonSummary(personId: 'x', fullName: 'Hija Prueba', birthDate: birth, lifecycle: lifecycle);

void main() {
  final now = DateTime(2026, 12, 2);

  test('días hasta los 18', () {
    expect(daysUntilAdult('2009-01-31', now), 60);
    expect(daysUntilAdult('2008-12-02', now), 0);
    expect(daysUntilAdult('2008-11-02', now), -30);
  });

  test('etapas: lejos, próxima, solo lectura, cerrada e independiente', () {
    expect(comingOfAgeStage(p('2010-01-01', lifecycle: 'dependent'), now), ComingOfAgeStage.none);
    expect(comingOfAgeStage(p('2009-01-31'), now), ComingOfAgeStage.upcoming);
    expect(comingOfAgeStage(p('2008-12-02'), now), ComingOfAgeStage.custody);
    expect(comingOfAgeStage(p('2008-11-02'), now), ComingOfAgeStage.custody);
    expect(comingOfAgeStage(p('2008-06-01'), now), ComingOfAgeStage.closed);
    expect(comingOfAgeStage(p('2009-01-31', lifecycle: 'independent'), now), ComingOfAgeStage.none);
  });

  test('mensajes', () {
    expect(comingOfAgeMessage(p('2009-01-31'), now), startsWith('Hija cumple 18 años en 60 días (31/1/2027)'));
    expect(comingOfAgeMessage(p('2008-12-02'), now), startsWith('¡Hija cumple 18 años hoy! Tienes solo lectura hasta el 2/3/2027'));
  });
}
