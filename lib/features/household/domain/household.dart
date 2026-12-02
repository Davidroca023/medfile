// Entidades y contrato del núcleo familiar (sin dependencias de Firebase).

enum SexAtBirth { female, male, other }

extension SexAtBirthLabel on SexAtBirth {
  String get label => switch (this) {
        SexAtBirth.female => 'Femenino',
        SexAtBirth.male => 'Masculino',
        SexAtBirth.other => 'Otro',
      };
}

/// Datos para crear una Persona.
class PersonInput {
  const PersonInput({
    required this.fullName,
    required this.birthDate,
    required this.sexAtBirth,
  });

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

enum MemberRole { guardian, adult, dependent }

class HouseholdMember {
  const HouseholdMember({
    required this.personId,
    required this.displayName,
    required this.role,
  });

  final String personId;
  final String displayName;
  final MemberRole role;
}

abstract interface class HouseholdRepository {
  /// Núcleo del usuario (null = todavía no tiene).
  Stream<String?> watchHouseholdId(String uid);

  Stream<List<HouseholdMember>> watchMembers(String householdId);

  Future<void> createHousehold({required String name, required PersonInput self});

  Future<void> addDependent({required String householdId, required PersonInput person});
}

/// Error con mensaje para mostrar al usuario.
class HouseholdException implements Exception {
  const HouseholdException(this.message);
  final String message;
  @override
  String toString() => message;
}
