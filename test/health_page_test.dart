import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/app_info.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/core/flavor.dart';
import 'package:medfile/features/ai/domain/ai_proposal.dart';
import 'package:medfile/features/ai/presentation/ai_providers.dart';
import 'package:medfile/features/ai/presentation/review_page.dart';
import 'package:medfile/features/auth/domain/auth_user.dart';
import 'package:medfile/features/auth/presentation/auth_providers.dart';
import 'package:medfile/features/clinical/domain/clinical_record.dart';
import 'package:medfile/features/clinical/presentation/clinical_providers.dart';
import 'package:medfile/features/documents/domain/medical_document.dart';
import 'package:medfile/features/documents/presentation/documents_providers.dart';
import 'package:medfile/features/growth/domain/growth.dart';
import 'package:medfile/features/growth/presentation/growth_providers.dart';
import 'package:medfile/features/health/presentation/health_page.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/household/presentation/household_providers.dart';
import 'package:medfile/features/household/presentation/person_access_page.dart';
import 'package:medfile/features/identity/presentation/identity_providers.dart';
import 'package:medfile/features/labs/domain/lab.dart';
import 'package:medfile/features/labs/presentation/lab_providers.dart';
import 'package:medfile/features/symptoms/presentation/symptoms_page.dart';

// Datos ficticios.
const members = [
  HouseholdMember(personId: 'p-ana', displayName: 'Ana Pérez', role: MemberRole.guardian, uid: 'u1'),
  HouseholdMember(personId: 'p-lucia', displayName: 'Lucía Pérez', role: MemberRole.dependent),
  HouseholdMember(personId: 'p-tio', displayName: 'Tío Juan', role: MemberRole.adult, uid: 'u3'),
];

final people = <String, PersonSummary?>{
  'p-ana': const PersonSummary(
    personId: 'p-ana',
    fullName: 'Ana Pérez',
    birthDate: '1990-01-01',
    sexAtBirth: 'female',
    isMe: true,
    canManage: true,
    canShare: true,
    canWrite: true,
  ),
  'p-lucia': PersonSummary(
    personId: 'p-lucia',
    fullName: 'Lucía Pérez',
    birthDate: DateTime.now().subtract(const Duration(days: 365 * 3)).toIso8601String().substring(0, 10),
    sexAtBirth: 'female',
    canShare: true,
    canWrite: true,
  ),
  'p-tio': null, // sin acceso a su historia
};

ClinicalRecord rec(RecordType t, String id, Map<String, Object?> v) =>
    ClinicalRecord(id: id, type: t, values: v);

List<Override> overrides({Map<String, List<MedicalDocument>> docs = const {}, bool ai = false}) => [
  appInfoProvider.overrideWithValue(const AppInfo(flavor: Flavor.dev, firebaseProjectId: 'demo')),
  authStateProvider.overrideWith((ref) => Stream.value(const AuthUser(uid: 'u1'))),
  currentUidProvider.overrideWithValue('u1'),
  householdIdProvider.overrideWith((ref) => Stream.value('hogar-1')),
  householdMembersProvider.overrideWith((ref) => Stream.value(members)),
  householdNoticesProvider.overrideWith((ref) => Stream.value(const [])),
  aiEnabledProvider.overrideWith((ref) => Stream.value(ai)),
  isAdminProvider.overrideWith((ref) => Stream.value(false)),
  personProvider.overrideWith((ref, pid) => Stream.value(people[pid])),
  personAccessProvider.overrideWith(
    (ref, pid) => Stream.value(const [
      AccessGrant(consentId: 'c1', granteeUid: 'u1', role: 'owner', basis: 'self', active: true),
    ]),
  ),
  pendingProposalsProvider.overrideWith(
    (ref, pid) => Stream.value(
      pid == 'p-lucia'
          ? const [AiProposal(id: 'a', type: ProposalType.allergy, values: {}, documentId: 'd', model: 'm')]
          : const <AiProposal>[],
    ),
  ),
  clinicalRecordsProvider.overrideWith((ref, key) {
    final (pid, type) = key;
    if (pid != 'p-lucia') return Stream.value(const []);
    return Stream.value(switch (type) {
      RecordType.allergy => [
        rec(type, 'a1', {'substance': 'Maní', 'severity': 'severe'}),
      ],
      RecordType.medication => [
        rec(type, 'm1', {'name': 'Amoxicilina', 'active': true, 'dose': '5 ml'}),
        rec(type, 'm2', {'name': 'Ibuprofeno', 'active': false}),
      ],
      RecordType.immunization => [
        rec(type, 'v1', {'vaccine': 'Triple viral', 'date': DateTime(2024, 5, 1)}),
      ],
      _ => const <ClinicalRecord>[],
    });
  }),
  measurementsProvider.overrideWith(
    (ref, pid) => Stream.value(
      pid == 'p-lucia'
          ? [
              Measurement(
                id: 'w1',
                indicator: GrowthIndicator.weight,
                value: 14.2,
                date: DateTime(2026, 6, 1),
              ),
              Measurement(
                id: 'h1',
                indicator: GrowthIndicator.height,
                value: 95.5,
                date: DateTime(2026, 6, 1),
              ),
            ]
          : const <Measurement>[],
    ),
  ),
  labSeriesProvider.overrideWith((ref, pid) => Stream.value(const <LabSeries>[])),
  symptomsProvider.overrideWith((ref, pid) => Stream.value(const [])),
  documentsProvider.overrideWith((ref, pid) => Stream.value(docs[pid] ?? const <MedicalDocument>[])),
];

Future<void> pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides(),
      child: MaterialApp(theme: AppTheme.light, home: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Salud de un menor: cabecera, alergias graves, KPI de crecimiento y registros', (tester) async {
    await pump(tester, const HealthPage(personId: 'p-lucia'));

    expect(find.text('Lucía Pérez'), findsWidgets);
    expect(find.text('Alergia grave: Maní'), findsOneWidget);
    expect(find.text('Compartir con el médico'), findsOneWidget);
    expect(find.text('1 dato por revisar'), findsOneWidget);
    // Menor: talla y peso de un vistazo.
    expect(find.text('95.5 cm'), findsOneWidget);
    expect(find.text('14.2 kg'), findsOneWidget);
    expect(find.text('Medicamentos activos'), findsWidgets);
    await tester.scrollUntilVisible(find.text('Amoxicilina'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Amoxicilina'), findsOneWidget);
    // Solo el activo cuando hay alguno activo.
    expect(find.text('Ibuprofeno'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Salud de un adulto muestra diagnósticos y alergias en lugar de talla y peso', (tester) async {
    await pump(tester, const HealthPage(personId: 'p-ana'));
    expect(find.text('Diagnósticos activos'), findsOneWidget);
    expect(find.text('Talla'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Sin registros de medicamentos.'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Salud sin acceso a la historia no muestra datos', (tester) async {
    await pump(tester, const HealthPage(personId: 'p-tio'));
    expect(find.text('Sin acceso'), findsOneWidget);
    expect(find.byTooltip('Acceso'), findsNothing);
  });

  testWidgets('el selector de persona solo ofrece historias que puedes ver', (tester) async {
    await pump(tester, const HealthPage(personId: 'p-ana'));
    await tester.tap(find.bySemanticsLabel(RegExp('Cambiar de persona')));
    await tester.pumpAndSettle();
    expect(find.text('¿De quién quieres ver la salud?'), findsOneWidget);
    expect(find.text('Lucía Pérez'), findsOneWidget);
    expect(find.text('Tío Juan'), findsNothing);
  });

  testWidgets('Acceso reúne quién tiene acceso, compartir, exportar y datos', (tester) async {
    await pump(tester, const PersonAccessPage(personId: 'p-ana'));
    expect(find.text('Quién tiene acceso'), findsOneWidget);
    expect(find.text('Tú'), findsOneWidget);
    expect(find.text('Compartir con el médico'), findsOneWidget);
    expect(find.text('Exportar historia'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Datos de la persona'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Datos de la persona'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
