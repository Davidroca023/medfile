import 'dart:async';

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

/// Reloj inyectable para poder probar la inactividad sin esperar 20 minutos.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Tiempo sin usar la app (en primer o segundo plano) tras el cual se pide de nuevo
/// huella/PIN (decisión D14).
const inactivityTimeout = Duration(minutes: 20);

/// Bloqueo de la app (true = bloqueada). Pide verificación al abrir la app o iniciar
/// sesión, y después de [inactivityTimeout] sin actividad.
class AppLockController extends Notifier<bool> {
  late DateTime _lastActivity;
  Timer? _ticker;

  DateTime _now() => ref.read(clockProvider)();

  @override
  bool build() {
    _lastActivity = _now();
    // Al cerrar sesión se vuelve a bloquear, para pedir verificación en el próximo ingreso.
    ref.listen(authStateProvider, (_, next) {
      if (next.hasValue && next.value == null) lock();
    });
    // Revisa la inactividad mientras la app está abierta.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => checkInactivity());
    ref.onDispose(() => _ticker?.cancel());
    return true;
  }

  void lock() => state = true;

  /// Registra que el usuario está usando la app (toques, desplazamientos, volver a ella).
  void registerActivity() {
    if (!state) _lastActivity = _now();
  }

  /// Bloquea si pasaron [inactivityTimeout] desde la última actividad.
  /// Se llama periódicamente y al volver de segundo plano.
  void checkInactivity() {
    if (!state && _now().difference(_lastActivity) >= inactivityTimeout) lock();
  }

  /// Al volver a la app: primero se revisa la inactividad (el tiempo en segundo plano
  /// cuenta) y, si sigue desbloqueada, cuenta como actividad.
  void onResume() {
    checkInactivity();
    registerActivity();
  }

  /// Ejecuta [action] (abrir cámara, galería o selector de PDF) y lo cuenta como actividad.
  Future<T> withoutAutoLock<T>(Future<T> Function() action) async {
    registerActivity();
    try {
      return await action();
    } finally {
      registerActivity();
    }
  }

  /// Al crear el núcleo en el primer uso (D39): la persona acaba de entrar con Google y está
  /// creando su núcleo, así que no se le pide huella hasta el próximo ingreso o tras 20 minutos.
  void unlockAfterOnboarding() {
    state = false;
    _lastActivity = _now();
  }

  Future<bool> unlock() async {
    final ok = await ref
        .read(deviceAuthenticatorProvider)
        .authenticate(reason: 'Desbloquea MedFile para ver la historia clínica');
    if (ok) {
      state = false;
      _lastActivity = _now();
    }
    return ok;
  }
}

final appLockProvider =
    NotifierProvider<AppLockController, bool>(AppLockController.new);
