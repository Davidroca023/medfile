import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'flavor.dart';

/// App Check (Fase 6.4): solo la app legítima puede usar Firestore, Storage y Functions.
/// En dev se usa el proveedor de depuración (token registrado en la consola); en prod, Play Integrity.
/// La renovación automática del token se deja explícita (D42): por defecto depende de la bandera
/// general de recolección de datos de Firebase, y si alguien la apagara las llamadas empezarían a fallar.
Future<void> activateAppCheck(Flavor flavor) async {
  final appCheck = FirebaseAppCheck.instance;
  await appCheck.activate(
    providerAndroid: flavor == Flavor.dev || kDebugMode
        ? const AndroidDebugProvider()
        : const AndroidPlayIntegrityProvider(),
  );
  await appCheck.setTokenAutoRefreshEnabled(true);
}

/// Error sin su mensaje: solo el tipo. Los mensajes pueden contener datos de la persona
/// (títulos, nombres), y a Crashlytics nunca llegan datos médicos (invariante 4).
class SanitizedError implements Exception {
  SanitizedError(Object error) : type = error.runtimeType.toString();
  final String type;
  @override
  String toString() => type;
}

/// Reporte de errores: tipo de error y pila (solo ubicaciones en el código), nunca el mensaje.
/// No se asocia ningún identificador de usuario.
void setUpCrashReporting() {
  final crashlytics = FirebaseCrashlytics.instance;
  FlutterError.onError = (details) {
    if (kDebugMode) FlutterError.presentError(details);
    crashlytics.recordError(SanitizedError(details.exception), details.stack, fatal: !details.silent);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    crashlytics.recordError(SanitizedError(error), stack, fatal: true);
    return true;
  };
}
