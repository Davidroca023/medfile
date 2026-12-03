import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'flavor.dart';

/// App Check (Fase 6.4): solo la app legítima puede usar Firestore, Storage y Functions.
/// En dev se usa el proveedor de depuración (token registrado en la consola); en prod, Play Integrity.
Future<void> activateAppCheck(Flavor flavor) => FirebaseAppCheck.instance.activate(
      providerAndroid: flavor == Flavor.dev || kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );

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
