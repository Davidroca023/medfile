import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/household/domain/household.dart';

void main() {
  test('PersonInput envía la fecha como AAAA-MM-DD y recorta el nombre', () {
    final p = PersonInput(
      fullName: '  Hija Prueba 1 ',
      birthDate: DateTime(2016, 8, 5),
      sexAtBirth: SexAtBirth.female,
    );
    expect(p.toJson(), {
      'fullName': 'Hija Prueba 1',
      'birthDate': '2016-08-05',
      'sexAtBirth': 'female',
    });
  });
}
