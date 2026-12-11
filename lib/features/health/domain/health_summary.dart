// Cálculos de Inicio y Salud que antes vivían en los widgets (Fase 6.2, D35).
// Dart puro: no depende de Firebase ni de Flutter.

import '../../clinical/domain/clinical_record.dart';
import '../../growth/domain/growth.dart';
import '../../household/domain/household.dart';

/// Medicamentos marcados como activos.
List<ClinicalRecord> activeMedicationsOf(List<ClinicalRecord> meds) =>
    meds.where((m) => m.values['active'] == true).toList();

/// Nombres de las alergias graves, en el orden en que llegan.
List<String> severeAllergyNames(List<ClinicalRecord> allergies) => [
  for (final a in allergies)
    if (a.values['severity'] == 'severe') a.title,
];

/// Diagnósticos que no están marcados como resueltos.
List<ClinicalRecord> activeConditionsOf(List<ClinicalRecord> conditions) =>
    conditions.where((c) => c.values['status'] != 'resolved').toList();

/// Medida más reciente de un indicador, o null si no hay.
Measurement? latestMeasurement(List<Measurement> measurements, GrowthIndicator indicator) => measurements
    .where((m) => m.indicator == indicator)
    .fold<Measurement?>(null, (best, m) => best == null || m.date.isAfter(best.date) ? m : best);

/// Menor de edad según la fecha de nacimiento (texto ISO). Sin fecha válida, no se asume menor.
bool isMinorAt(String birthDate, DateTime now) {
  final birth = DateTime.tryParse(birthDate);
  return birth != null && ageInMonths(birth, now) < 18 * 12;
}

/// Lo que muestra "De un vistazo" en Salud.
class HealthSummary {
  const HealthSummary({
    required this.isMinor,
    required this.activeMedications,
    required this.activeConditions,
    required this.severeAllergies,
    required this.allergyCount,
    required this.vaccineCount,
    this.latestHeight,
    this.latestWeight,
  });

  factory HealthSummary.compute({
    required String birthDate,
    required DateTime now,
    List<ClinicalRecord> medications = const [],
    List<ClinicalRecord> allergies = const [],
    List<ClinicalRecord> conditions = const [],
    List<ClinicalRecord> vaccines = const [],
    List<Measurement> measurements = const [],
  }) => HealthSummary(
    isMinor: isMinorAt(birthDate, now),
    activeMedications: activeMedicationsOf(medications),
    activeConditions: activeConditionsOf(conditions),
    severeAllergies: severeAllergyNames(allergies),
    allergyCount: allergies.length,
    vaccineCount: vaccines.length,
    latestHeight: latestMeasurement(measurements, GrowthIndicator.height),
    latestWeight: latestMeasurement(measurements, GrowthIndicator.weight),
  );

  final bool isMinor;
  final List<ClinicalRecord> activeMedications;
  final List<ClinicalRecord> activeConditions;
  final List<String> severeAllergies;
  final int allergyCount;
  final int vaccineCount;
  final Measurement? latestHeight;
  final Measurement? latestWeight;
}

/// Qué tan urgente es un aviso de Inicio.
enum UrgencyLevel { neutral, info, warning, error }

/// Tipo de aviso urgente de una persona en Inicio.
enum UrgentKind {
  invitation,
  severeAllergy,
  comingOfAge,
  careEvidence,
  careOverdue,
  pendingReview,
  medications,
}

class UrgentItem {
  const UrgentItem(this.kind, this.label, this.level);
  final UrgentKind kind;
  final String label;
  final UrgencyLevel level;
}

/// Lo urgente de una persona, en el orden en que pide atención.
List<UrgentItem> urgentItems({
  required PersonSummary? person,
  required HouseholdMember member,
  int pendingReview = 0,
  int activeMedications = 0,
  List<String> severeAllergies = const [],
}) => [
  if (member.invited) const UrgentItem(UrgentKind.invitation, 'Invitación pendiente', UrgencyLevel.warning),
  for (final a in severeAllergies)
    UrgentItem(UrgentKind.severeAllergy, 'Alergia grave: $a', UrgencyLevel.error),
  if (person?.parentsDecision == 'pending')
    const UrgentItem(UrgentKind.comingOfAge, 'Decidir acceso a los 18', UrgencyLevel.warning),
  if (person?.careStatus == 'evidence_pending')
    const UrgentItem(UrgentKind.careEvidence, 'Falta el respaldo del cuidado', UrgencyLevel.warning),
  if (person?.careStatus == 'review_overdue')
    const UrgentItem(UrgentKind.careOverdue, 'Revisión del cuidado vencida', UrgencyLevel.error),
  if (pendingReview > 0)
    UrgentItem(
      UrgentKind.pendingReview,
      pendingReview == 1 ? '1 por revisar' : '$pendingReview por revisar',
      UrgencyLevel.info,
    ),
  if (activeMedications > 0)
    UrgentItem(
      UrgentKind.medications,
      activeMedications == 1 ? '1 medicamento activo' : '$activeMedications medicamentos activos',
      UrgencyLevel.neutral,
    ),
];
