// Enlaces temporales para el médico (Fase 2.6). El token solo se ve al crearlo:
// el servidor guarda únicamente su hash.

class ShareLinkInfo {
  const ShareLinkInfo({
    required this.id,
    required this.expiresAt,
    required this.uses,
    required this.maxUses,
    required this.revoked,
    required this.categories,
    required this.includeRecords,
    required this.hasPin,
    this.lastOpenedAt,
  });

  final String id;
  final DateTime expiresAt;
  final int uses;
  final int maxUses;
  final bool revoked;
  final List<String> categories;
  final bool includeRecords;
  final bool hasPin;
  final DateTime? lastOpenedAt;

  bool isActive(DateTime now) => !revoked && expiresAt.isAfter(now) && uses < maxUses;
}

class NewShareLink {
  const NewShareLink({
    required this.categories,
    required this.includeRecords,
    required this.includeSensitive,
    required this.hours,
    this.pin,
  });

  /// ['all'] o ids del catálogo.
  final List<String> categories;
  final bool includeRecords;
  final bool includeSensitive;
  final int hours;
  final String? pin;
}

/// Opciones de vigencia que ofrece la app (horas → texto).
const shareDurations = {1: '1 hora', 24: '24 horas', 72: '3 días', 168: '7 días'};

String? validateShare(NewShareLink s) {
  if (s.categories.isEmpty && !s.includeRecords) {
    return 'Elige al menos una categoría de documentos o incluye los registros clínicos.';
  }
  final pin = s.pin;
  if (pin != null && pin.isNotEmpty && !RegExp(r'^\d{4,8}$').hasMatch(pin)) {
    return 'El PIN debe tener entre 4 y 8 números.';
  }
  return null;
}

/// Enlace que abre el médico: el token va en el fragmento (#) para que no quede
/// en los registros de ningún servidor.
String shareUrl(String baseUrl, String token) => '$baseUrl/#$token';

abstract interface class ShareRepository {
  Stream<List<ShareLinkInfo>> watch(String personId);

  /// Devuelve el token (solo se puede ver ahora).
  Future<String> create(String personId, NewShareLink link);

  Future<void> revoke(String personId, String linkId);
}

class ShareException implements Exception {
  const ShareException(this.message);
  final String message;
  @override
  String toString() => message;
}
