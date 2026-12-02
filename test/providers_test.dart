import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/auth/domain/auth_user.dart';
import 'package:medfile/features/auth/presentation/auth_providers.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/household/presentation/household_providers.dart';

/// Cuenta cuántas veces se abre una suscripción a la ficha de la persona.
class FakeHouseholdRepository implements HouseholdRepository {
  int personSubscriptions = 0;

  @override
  Stream<PersonSummary?> watchPerson(String personId) {
    personSubscriptions++;
    return Stream.value(const PersonSummary(personId: 'p1', fullName: 'Hija Prueba 1', birthDate: '2016-08-15'));
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('al cambiar de cuenta, la ficha de la persona se vuelve a consultar', () async {
    final auth = StreamController<AuthUser?>();
    final repo = FakeHouseholdRepository();
    final container = ProviderContainer(overrides: [
      authStateProvider.overrideWith((ref) => auth.stream),
      householdRepositoryProvider.overrideWithValue(repo),
    ]);
    addTearDown(container.dispose);
    final sub = container.listen(personProvider('p1'), (_, _) {});
    addTearDown(sub.close);

    auth.add(const AuthUser(uid: 'papa'));
    await Future<void>.delayed(Duration.zero);
    container.read(personProvider('p1'));
    final first = repo.personSubscriptions;

    auth.add(null); // cierra sesión
    await Future<void>.delayed(Duration.zero);
    auth.add(const AuthUser(uid: 'mama')); // entra otra cuenta
    await Future<void>.delayed(Duration.zero);
    container.read(personProvider('p1'));

    expect(repo.personSubscriptions, greaterThan(first));
    await auth.close();
  });
}
