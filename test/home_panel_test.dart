import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/app_info.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/core/flavor.dart';
import 'package:medfile/features/ai/domain/ai_proposal.dart';
import 'package:medfile/features/ai/presentation/ai_providers.dart';
import 'package:medfile/features/ai/presentation/review_page.dart';
import 'package:medfile/features/clinical/domain/clinical_record.dart';
import 'package:medfile/features/clinical/presentation/clinical_providers.dart';
import 'package:medfile/features/home/presentation/home_panel.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/household/presentation/household_providers.dart';
import 'package:medfile/features/identity/presentation/identity_providers.dart';
import 'package:medfile/features/notifications/push_service.dart';

const members = [
  HouseholdMember(personId: 'p-ana', displayName: 'Ana Pérez', role: MemberRole.guardian, uid: 'u1'),
  HouseholdMember(personId: 'p-lucia', displayName: 'Lucía Pérez', role: MemberRole.dependent),
  HouseholdMember(
    personId: 'p-andres',
    displayName: 'Andrés Gómez',
    role: MemberRole.guardian,
    invited: true,
  ),
];

final people = <String, PersonSummary?>{
  'p-ana': const PersonSummary(personId: 'p-ana', fullName: 'Ana Pérez', birthDate: '1990-01-01', isMe: true),
  'p-lucia': const PersonSummary(
    personId: 'p-lucia',
    fullName: 'Lucía Pérez',
    birthDate: '2019-05-01',
    canShare: true,
  ),
  'p-andres': null, // sin acceso a su historia
};

ClinicalRecord rec(RecordType t, Map<String, Object?> v) =>
    ClinicalRecord(id: '${v.hashCode}', type: t, values: v);

void main() {
  test('urgentChips ordena lo urgente y omite lo que no aplica', () {
    final chips = urgentChips(
      person: const PersonSummary(personId: 'x', fullName: 'X', birthDate: '', careStatus: 'review_overdue'),
      member: members[1],
      pendingReview: 2,
      activeMedications: 1,
      severeAllergies: const ['Penicilina'],
    );
    expect(chips.map((c) => c.label), [
      'Alergia grave: Penicilina',
      'Revisión del cuidado vencida',
      '2 por revisar',
      '1 medicamento activo',
    ]);
    expect(urgentChips(person: null, member: members[0]), isEmpty);
    expect(urgentChips(person: null, member: members[2]).single.label, 'Invitación pendiente');
  });

  testWidgets('Inicio muestra a cada persona con lo urgente y respeta el acceso', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appInfoProvider.overrideWithValue(const AppInfo(flavor: Flavor.dev, firebaseProjectId: 'demo')),
          currentUidProvider.overrideWithValue('u1'),
          householdIdProvider.overrideWith((ref) => Stream.value('hogar-1')),
          householdMembersProvider.overrideWith((ref) => Stream.value(members)),
          householdNoticesProvider.overrideWith((ref) => Stream.value(const [])),
          pendingInvitationsProvider.overrideWith((ref) => Stream.value(const {})),
          pushRegistrationProvider.overrideWith((ref) async {}),
          aiEnabledProvider.overrideWith((ref) => Stream.value(false)),
          isAdminProvider.overrideWith((ref) => Stream.value(false)),
          personProvider.overrideWith((ref, pid) => Stream.value(people[pid])),
          pendingProposalsProvider.overrideWith(
            (ref, pid) => Stream.value(
              pid == 'p-lucia'
                  ? const [
                      AiProposal(
                        id: 'a',
                        type: ProposalType.allergy,
                        values: {},
                        documentId: 'd',
                        model: 'm',
                      ),
                      AiProposal(
                        id: 'b',
                        type: ProposalType.allergy,
                        values: {},
                        documentId: 'd',
                        model: 'm',
                      ),
                    ]
                  : const <AiProposal>[],
            ),
          ),
          clinicalRecordsProvider.overrideWith((ref, key) {
            final (pid, type) = key;
            if (pid != 'p-lucia') return Stream.value(const []);
            return Stream.value(switch (type) {
              RecordType.allergy => [
                rec(type, {'substance': 'Maní', 'severity': 'severe'}),
                rec(type, {'substance': 'Polen', 'severity': 'mild'}),
              ],
              RecordType.medication => [
                rec(type, {'name': 'Amoxicilina', 'active': true}),
                rec(type, {'name': 'Ibuprofeno', 'active': false}),
              ],
              _ => const <ClinicalRecord>[],
            });
          }),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const HomePanel()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.text('Lucía Pérez'), findsOneWidget);
    expect(find.text('Alergia grave: Maní'), findsOneWidget);
    expect(find.text('Alergia grave: Polen'), findsNothing);
    expect(find.text('2 por revisar'), findsOneWidget);
    expect(find.text('1 medicamento activo'), findsOneWidget);
    // Compartir solo donde hay permiso (Lucía).
    expect(find.byTooltip('Compartir con el médico'), findsOneWidget);
    // Andrés: invitado, sin acceso a su historia.
    expect(find.text('Andrés Gómez'), findsOneWidget);
    expect(find.text('Invitación pendiente'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
