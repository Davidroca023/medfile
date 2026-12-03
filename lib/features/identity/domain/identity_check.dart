// Verificación de identidad (Fase 6.3, D25). Sin dependencias de Firebase.

enum IdentityStatus { none, pending, approved, rejected, expired }

/// Motivos de rechazo (mismas claves que el servidor, functions/src/identity.ts).
const rejectReasons = {
  'unreadable': 'Las fotos no se leen bien. Tómalas con buena luz y sin reflejos.',
  'mismatch': 'Los datos o la foto del documento no coinciden con tu ficha o con la selfie.',
  'invalid_document': 'El documento no es válido para verificar a un adulto.',
  'other': 'No pudimos verificar tu identidad. Inténtalo de nuevo.',
};

/// Estado de verificación de la cuenta actual.
class IdentityCheck {
  const IdentityCheck({required this.status, this.level = 1, this.rejectReason, this.reviewedAt});

  static const none = IdentityCheck(status: IdentityStatus.none);

  final IdentityStatus status;

  /// 1 cuenta Google, 2 documento + selfie.
  final int level;
  final String? rejectReason;
  final DateTime? reviewedAt;

  bool get verified => level >= 2;

  String get label => verified
      ? 'Identidad verificada'
      : switch (status) {
          IdentityStatus.pending => 'En revisión',
          IdentityStatus.rejected => 'No aprobada',
          IdentityStatus.expired => 'Vencida sin revisar',
          _ => 'Sin verificar',
        };
}

/// Solicitud pendiente, como la ve el administrador.
class PendingIdentityCheck {
  const PendingIdentityCheck({
    required this.uid,
    required this.requestId,
    required this.fullName,
    required this.idType,
    required this.idNumber,
    this.submittedAt,
  });

  final String uid;
  final String requestId;
  final String fullName;
  final String idType;
  final String idNumber;
  final DateTime? submittedAt;
}

/// Entidad (IPS, EPS, laboratorio) verificada a mano con NIT/RUES (nivel 3).
class Organization {
  const Organization({
    required this.id,
    required this.name,
    required this.nit,
    required this.type,
    required this.status,
  });

  final String id;
  final String name;
  final String nit;
  final String type;

  /// 'pending' | 'verified' | 'rejected'.
  final String status;
}

/// Proveedor de software médico (D23).
class ApiClientInfo {
  const ApiClientInfo({required this.id, required this.name, required this.nit, required this.status});

  final String id;
  final String name;
  final String? nit;

  /// 'pending' | 'verified' | 'suspended'.
  final String status;
}

/// Dígito de verificación del NIT (DIAN). Igual que en el servidor.
int nitCheckDigit(String base) {
  const weights = [3, 7, 13, 17, 19, 23, 29, 37, 41, 43, 47, 53, 59, 67, 71];
  final digits = base.split('').reversed.map(int.parse).toList();
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    sum += digits[i] * weights[i];
  }
  final r = sum % 11;
  return r > 1 ? 11 - r : r;
}

/// true si "900.123.456-7" tiene el dígito de verificación correcto.
bool validNit(String raw) {
  final m = RegExp(r'^(\d{6,15})-?(\d)$').firstMatch(raw.replaceAll(RegExp(r'[.\s]'), ''));
  return m != null && nitCheckDigit(m.group(1)!) == int.parse(m.group(2)!);
}

class IdentityException implements Exception {
  const IdentityException(this.message);
  final String message;
  @override
  String toString() => message;
}
