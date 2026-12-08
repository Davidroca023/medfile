// Entidades y contrato del núcleo familiar (sin dependencias de Firebase).

enum SexAtBirth { female, male, other }

extension SexAtBirthLabel on SexAtBirth {
  String get label => switch (this) {
    SexAtBirth.female => 'Femenino',
    SexAtBirth.male => 'Masculino',
    SexAtBirth.other => 'Otro',
  };
}

/// Tipo de documento de identidad colombiano (D25).
// Siglas oficiales en mayúscula: se guardan tal cual en Firestore y las validan las reglas.
// ignore: constant_identifier_names
enum IdType { RC, TI, CC, CE, PA, PPT }

extension IdTypeLabel on IdType {
  String get label => switch (this) {
    IdType.RC => 'Registro civil',
    IdType.TI => 'Tarjeta de identidad',
    IdType.CC => 'Cédula de ciudadanía',
    IdType.CE => 'Cédula de extranjería',
    IdType.PA => 'Pasaporte',
    IdType.PPT => 'Permiso por protección temporal',
  };

  /// Documentos que sirven para verificar a un adulto (nivel 2).
  bool get adult => const {IdType.CC, IdType.CE, IdType.PA, IdType.PPT}.contains(this);
}

/// Documento de identidad de una persona.
class IdDocument {
  const IdDocument({required this.type, required this.number});

  final IdType type;
  final String number;

  /// Solo letras y números, de 3 a 20 (lo mismo que validan las reglas de Firestore).
  static String? validate(String number) {
    final n = number.trim();
    if (!RegExp(r'^[A-Za-z0-9]{3,20}$').hasMatch(n)) return 'Escribe el número sin puntos ni espacios (3 a 20).';
    return null;
  }

  static IdDocument? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final type = IdType.values.asNameMap()[raw['type']];
    final number = raw['number'];
    return type == null || number is! String || number.isEmpty ? null : IdDocument(type: type, number: number);
  }

  Map<String, String> toJson() => {'type': type.name, 'number': number.trim()};

  String get display => ' ';
}

/// Datos para crear una Persona.
class PersonInput {
  const PersonInput({required this.fullName, required this.birthDate, required this.sexAtBirth});

  final String fullName;
  final DateTime birthDate;
  final SexAtBirth sexAtBirth;

  /// Formato que espera el servidor: AAAA-MM-DD.
  String get birthDateIso =>
      '${birthDate.year.toString().padLeft(4, '0')}-'
      '${birthDate.month.toString().padLeft(2, '0')}-'
      '${birthDate.day.toString().padLeft(2, '0')}';

  Map<String, Object> toJson() => {
    'fullName': fullName.trim(),
    'birthDate': birthDateIso,
    'sexAtBirth': sexAtBirth.name,
  };
}

/// cared: adulto a cargo de un cuidador (D19).
enum MemberRole { guardian, adult, dependent, cared }

class HouseholdMember {
  const HouseholdMember({
    required this.personId,
    required this.displayName,
    required this.role,
    this.uid,
    this.invited = false,
  });

  final String personId;
  final String displayName;
  final MemberRole role;
  final String? uid;

  /// Invitación enviada y aún no aceptada.
  final bool invited;
}

/// Estado del correo de una invitación pendiente (Fase 2.1).
enum InvitationEmailState { sending, sent, failed, expired }

extension InvitationEmailStateLabel on InvitationEmailState {
  String get label => switch (this) {
    InvitationEmailState.sending => 'Enviando el correo de invitación…',
    InvitationEmailState.sent => 'Le enviamos un correo',
    InvitationEmailState.failed => 'No se pudo enviar el correo',
    InvitationEmailState.expired => 'Invitación vencida',
  };
}

/// Invitación del núcleo (la escribe solo el servidor). Sin el correo: la app no lo necesita.
class HouseholdInvitation {
  const HouseholdInvitation({
    required this.id,
    required this.personId,
    required this.status,
    required this.expiresAt,
    this.emailStatus,
    this.emailSentAt,
  });

  final String id;
  final String personId;

  /// 'pending' | 'accepted' | 'replaced'.
  final String status;
  final DateTime expiresAt;

  /// 'sent' | 'failed' | null (todavía no se ha intentado).
  final String? emailStatus;
  final DateTime? emailSentAt;

  bool get pending => status == 'pending';

  bool expired(DateTime now) => !expiresAt.isAfter(now);

  InvitationEmailState emailState(DateTime now) {
    if (expired(now)) return InvitationEmailState.expired;
    return switch (emailStatus) {
      'sent' => InvitationEmailState.sent,
      'failed' => InvitationEmailState.failed,
      _ => InvitationEmailState.sending,
    };
  }

  /// Se puede reenviar si sigue pendiente y no venció (el servidor lo vuelve a comprobar).
  bool canResend(DateTime now) => pending && !expired(now);
}

/// Resumen de una Persona (solo lo que el usuario puede leer).
class PersonSummary {
  const PersonSummary({
    required this.personId,
    required this.fullName,
    required this.birthDate,
    this.sexAtBirth = '',
    this.canManage = false,
    this.canShare = false,
    this.canWrite = false,
    this.lifecycle = 'independent',
    this.isMe = false,
    this.parentsDecision,
    this.isCaregiver = false,
    this.careStatus,
    this.careReviewDueAt,
    this.careEvidenceDocId,
    this.idDocument,
  });

  final String personId;
  final String fullName;
  final String birthDate;

  /// 'female' | 'male' | 'other' (elige las curvas de la OMS).
  final String sexAtBirth;

  /// El usuario actual administra esta historia (puede dar y quitar accesos).
  final bool canManage;

  /// Puede crear enlaces temporales para el médico (permiso 'share').
  final bool canShare;

  /// Puede agregar y editar registros (permiso 'write'). Decide qué personas ofrece el botón +.
  final bool canWrite;

  /// 'dependent' | 'transition_pending' | 'independent' (lo escribe el servidor).
  final String lifecycle;

  /// Esta historia es la del usuario actual (linkedUid).
  final bool isMe;

  /// Mayoría de edad: 'pending' | 'keep' | 'revoke' (null si no aplica).
  final String? parentsDecision;

  /// El usuario actual es cuidador de esta persona (D19).
  final bool isCaregiver;

  /// Adulto a cargo: 'evidence_pending' | 'active' | 'review_overdue' (null si no aplica).
  final String? careStatus;
  final DateTime? careReviewDueAt;

  /// Documento de respaldo vigente del cuidado (categoría respaldo_cuidado).
  final String? careEvidenceDocId;

  /// Documento de identidad (opcional; viaja en FHIR como Patient.identifier).
  final IdDocument? idDocument;
}

/// Quién tiene acceso a la historia de una persona (un consentimiento).
class AccessGrant {
  const AccessGrant({
    required this.consentId,
    required this.granteeUid,
    required this.role,
    required this.basis,
    required this.active,
    this.validUntil,
    this.verificationLevel = 0,
  });

  final String consentId;
  final String granteeUid;
  final String role;
  final String basis;
  final bool active;
  final DateTime? validUntil;

  /// 0 confianza familiar, 1 cuenta Google, 2 documento + selfie (D25).
  final int verificationLevel;

  /// El acceso de la persona a su propia historia no se puede revocar.
  bool get revocable => active && basis != 'self';

  String get roleLabel => switch (role) {
    'owner' => 'Dueño de la historia',
    'guardian' => 'Acudiente',
    'caregiver' => 'Cuidador',
    _ => 'Solo lectura',
  };
}

/// Aviso del núcleo que genera el servidor (por ahora: mayoría de edad, D18).
class HouseholdNotice {
  const HouseholdNotice({
    required this.personId,
    required this.milestone,
    required this.adultAt,
    this.type = 'coming_of_age',
  });

  /// 'coming_of_age' | 'care_review'.
  final String type;
  final String personId;

  /// Hito de aviso: 90, 60, 30, 15, 5 o 0 días antes de los 18.
  final int milestone;

  /// Fecha del evento: cumpleaños 18 (coming_of_age) o vencimiento de la revisión (care_review).
  final DateTime adultAt;
}

abstract interface class HouseholdRepository {
  /// Núcleo del usuario (null = todavía no tiene).
  Stream<String?> watchHouseholdId(String uid);

  Stream<List<HouseholdMember>> watchMembers(String householdId);

  /// Avisos de mayoría de edad del núcleo; uno por persona (el hito más reciente).
  Stream<List<HouseholdNotice>> watchNotices(String householdId);

  Future<void> createHousehold({required String name, required PersonInput self});

  Future<void> addDependent({required String householdId, required PersonInput person});

  /// Invitaciones del núcleo (para mostrar el estado del correo).
  Stream<List<HouseholdInvitation>> watchInvitations(String householdId);

  /// Vuelve a enviar el correo de una invitación pendiente. Devuelve true si se envió.
  Future<bool> resendInvitation({required String householdId, required String invitationId});

  /// Invita al cónyuge: el servidor le envía un correo; la invitación se acepta al iniciar sesión con ese correo.
  Future<void> inviteSpouse({required String householdId, required String email, required PersonInput spouse});

  /// Acepta las invitaciones pendientes del correo de la cuenta. Devuelve cuántas aceptó.
  Future<int> acceptInvitations();

  /// Emite null si el usuario no tiene acceso a esa persona.
  Stream<PersonSummary?> watchPerson(String personId);

  /// Consentimientos activos de la persona. Quien no administra la historia solo ve el suyo ([onlyMine]).
  Stream<List<AccessGrant>> watchAccess(String personId, {bool onlyMine = false});

  Future<void> revokeAccess({required String personId, required String consentId});

  /// Da acceso a otro adulto activo del núcleo (solo quien administra la historia).
  /// [asCaregiver]: como cuidador (ver, agregar y compartir con el médico), solo para adultos (D19).
  Future<void> grantAccess({required String personId, required String granteeUid, bool asCaregiver = false});

  /// Guarda o borra (null) el documento de identidad de la persona (requiere permiso de escribir).
  Future<void> setIdDocument({required String personId, IdDocument? document});

  /// Crea la historia de un adulto a cargo; quien la crea queda como cuidador. Devuelve su id.
  Future<String> createCaredAdult({required String householdId, required PersonInput person, required String basis});

  /// Adjunta el documento de respaldo del cuidado (ya subido).
  Future<void> confirmCareEvidence({required String personId, required String documentId});

  /// Revisión anual del cuidado. Devuelve la próxima fecha (AAAA-MM-DD).
  Future<String?> confirmCareReview({required String personId});

  /// Mayoría de edad: invita a la persona a tomar el control de su propia historia.
  Future<void> inviteToOwnHistory({required String personId, required String email});

  /// Mayoría de edad: la persona decide si sus acudientes conservan acceso.
  /// Devuelve la fecha (AAAA-MM-DD) hasta la que sigue la patria potestad, si aún es menor.
  Future<String?> setParentsAccess({required String personId, required bool keep});
}

/// Error con mensaje para mostrar al usuario.
class HouseholdException implements Exception {
  const HouseholdException(this.message);
  final String message;
  @override
  String toString() => message;
}
