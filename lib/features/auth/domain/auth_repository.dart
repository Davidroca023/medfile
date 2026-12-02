import 'auth_user.dart';

/// Contrato de autenticación. La implementación con Firebase vive en `data/`.
abstract interface class AuthRepository {
  /// Emite el usuario actual cada vez que cambia la sesión (null = sin sesión).
  Stream<AuthUser?> authStateChanges();

  AuthUser? get currentUser;

  /// Inicia sesión con Google. Devuelve null si el usuario canceló.
  Future<AuthUser?> signInWithGoogle();

  Future<void> signOut();
}

/// Verificación de identidad en el dispositivo (huella, rostro o PIN).
abstract interface class DeviceAuthenticator {
  /// true si el usuario se verificó (o si el dispositivo no tiene ningún bloqueo).
  Future<bool> authenticate({required String reason});
}
