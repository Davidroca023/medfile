import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/core/firebase_setup.dart';
import 'package:medfile/core/flavor.dart';
import 'package:medfile/core/router.dart';
import 'package:medfile/features/auth/domain/auth_repository.dart';
import 'package:medfile/features/auth/domain/auth_user.dart';
import 'package:medfile/features/auth/presentation/auth_providers.dart';

class FakeAuthRepository implements AuthRepository {
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  void emit(AuthUser? user) {
    _user = user;
    _controller.add(user);
  }

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser?> signInWithGoogle() async {
    emit(const AuthUser(uid: 'u1', displayName: 'Ana Prueba'));
    return _user;
  }

  @override
  Future<void> signOut() async => emit(null);
}

class FakeDeviceAuthenticator implements DeviceAuthenticator {
  FakeDeviceAuthenticator(this.result);
  bool result;
  int calls = 0;

  @override
  Future<bool> authenticate({required String reason}) async {
    calls++;
    return result;
  }
}

void main() {
  group('Flavor y Firebase', () {
    test('Flavor.fromName usa dev por defecto', () {
      expect(Flavor.fromName('prod'), Flavor.prod);
      expect(Flavor.fromName('dev'), Flavor.dev);
      expect(Flavor.fromName(null), Flavor.dev);
    });

    test('Cada flavor apunta a su proyecto Firebase', () {
      expect(firebaseOptionsFor(Flavor.dev).projectId, 'medfile-dev');
      expect(firebaseOptionsFor(Flavor.prod).projectId, 'medfile-prod');
    });
  });

  group('resolveRedirect', () {
    String? go(String loc,
            {bool known = true, bool signedIn = false, bool locked = true, bool? hasHousehold = true}) =>
        resolveRedirect(
            location: loc, authKnown: known, signedIn: signedIn, locked: locked, hasHousehold: hasHousehold);

    test('sin núcleo va a crearlo; mientras se consulta, espera', () {
      expect(go(Routes.home, signedIn: true, locked: false, hasHousehold: false), Routes.createHousehold);
      expect(go(Routes.createHousehold, signedIn: true, locked: false, hasHousehold: false), isNull);
      expect(go(Routes.home, signedIn: true, locked: false, hasHousehold: null), Routes.loading);
    });

    test('con núcleo puede abrir otras pantallas, pero no las de acceso', () {
      expect(go(Routes.addPerson, signedIn: true, locked: false), isNull);
      expect(go(Routes.createHousehold, signedIn: true, locked: false), Routes.home);
    });

    test('con núcleo, el bloqueo tiene prioridad sobre cualquier pantalla', () {
      expect(go(Routes.addPerson, signedIn: true, locked: true), Routes.unlock);
    });

    test('el primer uso, sin núcleo todavía, no pide huella (D39)', () {
      expect(go(Routes.unlock, signedIn: true, locked: true, hasHousehold: false), Routes.createHousehold);
      expect(go(Routes.createHousehold, signedIn: true, locked: true, hasHousehold: false), isNull);
      expect(go(Routes.home, signedIn: true, locked: true, hasHousehold: null), Routes.loading);
    });

    test('mientras no se sabe la sesión, espera cargando', () {
      expect(go(Routes.home, known: false), Routes.loading);
      expect(go(Routes.loading, known: false), isNull);
    });

    test('sin sesión siempre va al login', () {
      expect(go(Routes.home), Routes.signIn);
      expect(go(Routes.unlock), Routes.signIn);
      expect(go(Routes.signIn), isNull);
    });

    test('con sesión pero bloqueada va a desbloquear, incluso desde el inicio', () {
      expect(go(Routes.home, signedIn: true), Routes.unlock);
      expect(go(Routes.signIn, signedIn: true), Routes.unlock);
      expect(go(Routes.unlock, signedIn: true), isNull);
    });

    test('con sesión y desbloqueada va al inicio', () {
      expect(go(Routes.unlock, signedIn: true, locked: false), Routes.home);
      expect(go(Routes.loading, signedIn: true, locked: false), Routes.home);
      expect(go(Routes.home, signedIn: true, locked: false), isNull);
    });
  });

  group('AppLockController', () {
    late FakeAuthRepository auth;
    late FakeDeviceAuthenticator device;
    late ProviderContainer container;

    setUp(() {
      auth = FakeAuthRepository();
      device = FakeDeviceAuthenticator(true);
      container = ProviderContainer(overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        deviceAuthenticatorProvider.overrideWithValue(device),
      ]);
      addTearDown(container.dispose);
    });

    test('empieza bloqueada', () {
      expect(container.read(appLockProvider), isTrue);
    });

    test('al crear el núcleo en el primer uso queda desbloqueada sin pedir huella (D39)', () {
      container.read(appLockProvider.notifier).unlockAfterOnboarding();
      expect(container.read(appLockProvider), isFalse);
      expect(device.calls, 0);
    });

    test('se desbloquea solo si la verificación del dispositivo es exitosa', () async {
      device.result = false;
      expect(await container.read(appLockProvider.notifier).unlock(), isFalse);
      expect(container.read(appLockProvider), isTrue);

      device.result = true;
      expect(await container.read(appLockProvider.notifier).unlock(), isTrue);
      expect(container.read(appLockProvider), isFalse);
    });

    group('inactividad de 20 minutos (D14)', () {
      late DateTime now;
      late ProviderContainer c;

      setUp(() {
        now = DateTime(2026, 12, 2, 10);
        c = ProviderContainer(overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          deviceAuthenticatorProvider.overrideWithValue(device),
          clockProvider.overrideWithValue(() => now),
        ]);
        addTearDown(c.dispose);
      });

      test('no se bloquea antes de 20 minutos, aunque la app pase a segundo plano', () async {
        await c.read(appLockProvider.notifier).unlock();
        now = now.add(const Duration(minutes: 19));
        c.read(appLockProvider.notifier).onResume();
        expect(c.read(appLockProvider), isFalse);
      });

      test('la actividad reinicia el conteo', () async {
        final lock = c.read(appLockProvider.notifier);
        await lock.unlock();
        now = now.add(const Duration(minutes: 15));
        lock.registerActivity();
        now = now.add(const Duration(minutes: 15));
        lock.checkInactivity();
        expect(c.read(appLockProvider), isFalse);
      });

      test('a los 20 minutos sin actividad se bloquea, en primer o segundo plano', () async {
        final lock = c.read(appLockProvider.notifier);
        await lock.unlock();
        now = now.add(inactivityTimeout);
        lock.checkInactivity();
        expect(c.read(appLockProvider), isTrue);

        await lock.unlock();
        now = now.add(const Duration(minutes: 25)); // en segundo plano
        lock.onResume();
        expect(c.read(appLockProvider), isTrue);
      });
    });

    test('al cerrar sesión se vuelve a bloquear', () async {
      container.listen(authStateProvider, (_, _) {});
      await auth.signInWithGoogle();
      await container.read(appLockProvider.notifier).unlock();
      expect(container.read(appLockProvider), isFalse);

      await auth.signOut();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(appLockProvider), isTrue);
    });
  });
}
