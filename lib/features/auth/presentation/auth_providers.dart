import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/firebase_auth_repository.dart';
import '../data/local_device_authenticator.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_user.dart';

final authRepositoryProvider =
    Provider<AuthRepository>((ref) => FirebaseAuthRepository());

final deviceAuthenticatorProvider =
    Provider<DeviceAuthenticator>((ref) => LocalDeviceAuthenticator());

final authStateProvider = StreamProvider<AuthUser?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// Bloqueo de la app: empieza bloqueada y se vuelve a bloquear al pasar a segundo plano.
class AppLockController extends Notifier<bool> {
  @override
  bool build() {
    // Al cerrar sesión se vuelve a bloquear, para pedir verificación en el próximo ingreso.
    ref.listen(authStateProvider, (_, next) {
      if (next.hasValue && next.value == null) lock();
    });
    return true; // true = bloqueada
  }

  void lock() => state = true;

  int _externalActivities = 0;

  /// Al pasar a segundo plano: bloquea, salvo que la propia app haya abierto la
  /// cámara o un selector de archivos (si no, se perdería la foto recién tomada).
  void lockOnBackground() {
    if (_externalActivities == 0) lock();
  }

  /// Ejecuta [action] (abrir cámara, galería o selector de PDF) sin bloquear la app.
  Future<T> withoutAutoLock<T>(Future<T> Function() action) async {
    _externalActivities++;
    try {
      return await action();
    } finally {
      _externalActivities--;
    }
  }

  Future<bool> unlock() async {
    final ok = await ref
        .read(deviceAuthenticatorProvider)
        .authenticate(reason: 'Desbloquea MedFile para ver la historia clínica');
    if (ok) state = false;
    return ok;
  }
}

final appLockProvider =
    NotifierProvider<AppLockController, bool>(AppLockController.new);
