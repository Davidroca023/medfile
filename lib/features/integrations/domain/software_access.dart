// Software del consultorio conectado a la historia (D23). Puro: sin Firebase.

/// Qué puede autorizar la familia (mismas claves que el servidor: functions/src/fhir/mapping.ts).
const softwareSections = {
  'clinical': 'Alergias, medicamentos, diagnósticos, vacunas y antecedentes',
  'growth': 'Crecimiento (peso, talla)',
  'labs': 'Resultados de laboratorio',
  'documents': 'Lista de documentos',
};

/// Vigencias permitidas (días) y su texto.
const softwareDurations = {1: '1 día', 30: '30 días', 365: '1 año'};

/// Entidad (IPS, consultorio) que usa el software (D26). El nombre solo llega si MedFile la verificó.
class SoftwareOrganization {
  const SoftwareOrganization({required this.nit, this.name, required this.verified});
  final String nit;
  final String? name;
  final bool verified;

  static SoftwareOrganization? fromJson(Object? raw) {
    if (raw is! Map || raw['nit'] is! String) return null;
    return SoftwareOrganization(nit: raw['nit'] as String, name: raw['name'] as String?, verified: raw['verified'] == true);
  }

  /// "Clínica X (verificada)" o "Entidad con NIT 123-4 (sin verificar)".
  String get label => verified && name != null ? '$name (verificada)' : 'Entidad con NIT $nit (sin verificar)';
}

class SoftwareRequest {
  const SoftwareRequest({required this.clientName, this.nit, required this.verified, this.organization});
  final String clientName;
  final String? nit;
  final bool verified;
  final SoftwareOrganization? organization;
}

class SoftwareAccess {
  const SoftwareAccess({
    required this.consentId,
    required this.clientName,
    required this.sections,
    required this.files,
    this.validUntil,
    this.organization,
  });

  final String consentId;
  final String clientName;
  final SoftwareOrganization? organization;

  /// "Clínica X (verificada), con el software Y" o solo el software.
  String get title => organization == null ? clientName : '${organization!.label}, con el software $clientName';
  final List<String> sections;
  final bool files;
  final DateTime? validUntil;

  String get sectionsLabel => [
        for (final s in sections) softwareSections[s]?.split(' (').first.split(',').first ?? s,
        if (files) 'archivos',
      ].join(' · ');
}

class AccessLogEntry {
  const AccessLogEntry({required this.who, required this.kind, required this.at, required this.what});
  final String who;
  final String kind; // 'client' | 'link'
  final DateTime at;
  final List<String> what;

  /// Tipos FHIR → texto para la familia.
  String get whatLabel {
    const names = {
      'Patient': 'datos personales',
      'AllergyIntolerance': 'alergias',
      'MedicationStatement': 'medicamentos',
      'Condition': 'diagnósticos',
      'Immunization': 'vacunas',
      'FamilyMemberHistory': 'antecedentes',
      'Observation': 'mediciones y laboratorio',
      'DocumentReference': 'documentos',
      'Binary': 'archivos',
    };
    if (kind == 'link') return 'Abrió el enlace temporal';
    return 'Consultó: ${what.map((t) => names[t] ?? t).toSet().join(', ')}';
  }
}

/// El usuario puede pegar la URL del QR o escribir el código con o sin guion.
String? normalizeSoftwareCode(String raw) {
  final fromUrl = RegExp(r'[?&]code=([A-Za-z-]+)').firstMatch(raw)?.group(1);
  final code = (fromUrl ?? raw).toUpperCase().replaceAll(RegExp('[^A-Z]'), '');
  const alphabet = 'BCDFGHJKLMNPQRSTVWXZ';
  if (code.length != 8 || code.split('').any((c) => !alphabet.contains(c))) return null;
  return '${code.substring(0, 4)}-${code.substring(4)}';
}

class SoftwareException implements Exception {
  const SoftwareException(this.message);
  final String message;
  @override
  String toString() => message;
}
