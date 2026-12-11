/// Mensajes de error comunes de la app (Fase 6.2, D35). Dart puro: los repositorios pasan el
/// código de Firebase y aquí se decide el texto, para que "sin conexión" o "sin permiso" se lean
/// igual en todas las pantallas. Nunca incluye datos de la persona.
library;

const offlineMessage = 'Sin conexión. Revisa tu internet e inténtalo de nuevo.';
const permissionMessage = 'No tienes permiso para hacer esto.';
const sessionMessage = 'Tu sesión se cerró. Vuelve a iniciar sesión.';
const genericMessage = 'No se pudo completar la operación.';

const _offlineCodes = {'unavailable', 'deadline-exceeded', 'network-request-failed', 'retry-limit-exceeded'};

/// Códigos con los que las Cloud Functions responden un mensaje propio, en español y sin datos
/// médicos. Con los demás (`internal`, `unknown`…) el mensaje no sirve a la persona.
const _serverMessageCodes = {
  'invalid-argument',
  'failed-precondition',
  'not-found',
  'already-exists',
  'permission-denied',
  'resource-exhausted',
  'out-of-range',
  'aborted',
};

bool isOfflineCode(String code) => _offlineCodes.contains(code);

/// Error de una función invocable (`FirebaseFunctionsException`).
String callableErrorMessage(String code, String? serverMessage, {String fallback = genericMessage}) {
  if (isOfflineCode(code)) return offlineMessage;
  if (code == 'unauthenticated') return sessionMessage;
  final message = serverMessage?.trim() ?? '';
  if (_serverMessageCodes.contains(code) && message.isNotEmpty) return message;
  if (code == 'permission-denied') return permissionMessage;
  return fallback;
}

/// Error de Firestore o Storage (`FirebaseException`). [permission] es el texto propio de la
/// pantalla cuando las reglas rechazan la escritura.
String dataErrorMessage(String code, {required String fallback, String? permission}) {
  if (isOfflineCode(code)) return offlineMessage;
  if (code == 'unauthenticated') return sessionMessage;
  if (code == 'permission-denied' || code == 'unauthorized') return permission ?? permissionMessage;
  return fallback;
}
