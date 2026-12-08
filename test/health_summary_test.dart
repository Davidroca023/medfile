import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/core/errors.dart';
import 'package:medfile/features/clinical/domain/clinical_record.dart';
import 'package:medfile/features/growth/domain/growth.dart';
import 'package:medfile/features/health/domain/health_summary.dart';
import 'package:medfile/features/household/domain/household.dart';

// Datos ficticios.
ClinicalRecord rec(RecordType t, String id, Map<String, Object?> v) =>
    ClinicalRecord(id: id, type: t, values: v);

void main() {
  final now = DateTime(2026, 12, 8);

  group('HealthSummary', () {
    test('cuenta activos, alergias graves y la medida más reciente', () {
      final s = HealthSummary.compute(
        birthDate: '2019-05-01',
        now: now,
        medications: [
          rec(RecordType.medication, 'm1', {'name': 'A', 'active': true}),
          rec(RecordType.medication, 'm2', {'name': 'B', 'active': false}),
        ],
        allergies: [
          rec(RecordType.allergy, 'a1', {'substance': 'Maní', 'severity': 'severe'}),
          rec(RecordType.allergy, 'a2', {'substance': 'Polvo', 'severity': 'mild'}),
        ],
        conditions: [
          rec(RecordType.condition, 'c1', {'name': 'X', 'status': 'active'}),
          rec(RecordType.condition, 'c2', {'name': 'Y', 'status': 'resolved'}),
        ],
        vaccines: [
          rec(RecordType.immunization, 'v1', {'vaccine': 'Z'}),
        ],
        measurements: [
          Measurement(id: 'h1', indicator: GrowthIndicator.height, value: 90, date: DateTime(2026, 1, 1)),
          Measurement(id: 'h2', indicator: GrowthIndicator.height, value: 95, date: DateTime(2026, 6, 1)),
        ],
      );
      expect(s.isMinor, isTrue);
      expect(s.activeMedications.map((m) => m.id), ['m1']);
      expect(s.activeConditions.map((c) => c.id), ['c1']);
      expect(s.severeAllergies, ['Maní']);
      expect(s.allergyCount, 2);
      expect(s.vaccineCount, 1);
      expect(s.latestHeight?.id, 'h2');
      expect(s.latestWeight, isNull);
    });

    test('adulto o sin fecha de nacimiento no es menor', () {
      expect(isMinorAt('1990-01-01', now), isFalse);
      expect(isMinorAt('', now), isFalse);
      expect(isMinorAt('2010-01-01', now), isTrue);
    });
  });

  test('urgentItems ordena lo urgente y da su nivel', () {
    final items = urgentItems(
      person: const PersonSummary(personId: 'x', fullName: 'X', birthDate: '', careStatus: 'review_overdue'),
      member: const HouseholdMember(personId: 'x', displayName: 'X', role: MemberRole.cared),
      pendingReview: 2,
      activeMedications: 1,
      severeAllergies: const ['Maní'],
    );
    expect(items.map((i) => i.label), [
      'Alergia grave: Maní',
      'Revisión del cuidado vencida',
      '2 por revisar',
      '1 medicamento activo',
    ]);
    expect(items.map((i) => i.level), [
      UrgencyLevel.error,
      UrgencyLevel.error,
      UrgencyLevel.info,
      UrgencyLevel.neutral,
    ]);
  });

  group('mensajes de error', () {
    test('sin conexión se dice igual en todas partes', () {
      expect(dataErrorMessage('unavailable', fallback: 'x'), offlineMessage);
      expect(callableErrorMessage('deadline-exceeded', 'DEADLINE'), offlineMessage);
    });

    test('sin permiso usa el texto de la pantalla o el común', () {
      expect(dataErrorMessage('permission-denied', fallback: 'x', permission: 'propio'), 'propio');
      expect(dataErrorMessage('unauthorized', fallback: 'x'), permissionMessage);
      expect(dataErrorMessage('unauthenticated', fallback: 'x'), sessionMessage);
      expect(dataErrorMessage('aborted', fallback: 'x'), 'x');
    });

    test('el mensaje del servidor solo se muestra si es de negocio', () {
      expect(callableErrorMessage('failed-precondition', 'Falta la fecha.'), 'Falta la fecha.');
      expect(callableErrorMessage('internal', 'INTERNAL'), genericMessage);
      expect(callableErrorMessage('internal', null, fallback: 'propio'), 'propio');
      expect(callableErrorMessage('permission-denied', null), permissionMessage);
    });
  });
}
