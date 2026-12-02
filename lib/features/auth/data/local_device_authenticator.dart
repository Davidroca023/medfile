import 'package:local_auth/local_auth.dart';

import '../domain/auth_repository.dart';

/// Huella / rostro con respaldo del PIN o patrón del teléfono.
class LocalDeviceAuthenticator implements DeviceAuthenticator {
  LocalDeviceAuthenticator([LocalAuthentication? localAuth])
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<bool> authenticate({required String reason}) async {
    // Sin ningún bloqueo configurado en el teléfono no hay nada que verificar.
    if (!await _localAuth.isDeviceSupported()) return true;
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException {
      return false;
    }
  }
}
