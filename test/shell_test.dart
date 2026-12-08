import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/household/presentation/household_providers.dart';
import 'package:medfile/features/identity/presentation/identity_providers.dart';
import 'package:medfile/features/shell/presentation/add_sheet.dart';
import 'package:medfile/features/shell/presentation/app_shell.dart';
import 'package:medfile/features/shell/presentation/shell_providers.dart';

/// Núcleo ficticio: Ana (tú, escribe), Lucía (menor, escribe) y Rosa (solo lectura).
const members = [
  HouseholdMember(personId: 'p-ana', displayName: 'Ana', role: MemberRole.guardian, uid: 'u1'),
  HouseholdMember(personId: 'p-lucia', displayName: 'Lucía', role: MemberRole.dependent),
  HouseholdMember(personId: 'p-rosa', displayName: 'Rosa', role: MemberRole.cared),
];

final people = {
  'p-ana': const PersonSummary(
    personId: 'p-ana',
    fullName: 'Ana Pérez',
    birthDate: '1990-01-01',
    canWrite: true,
    isMe: true,
  ),
  'p-lucia': const PersonSummary(
    personId: 'p-lucia',
    fullName: 'Lucía Pérez',
    birthDate: '2019-05-01',
    canWrite: true,
  ),
  'p-rosa': const PersonSummary(personId: 'p-rosa', fullName: 'Rosa Gómez', birthDate: '1948-02-01'),
};

List<Override> householdOverrides() => [
  householdMembersProvider.overrideWith((ref) => Stream.value(members)),
  personProvider.overrideWith((ref, pid) => Stream.value(people[pid])),
  myPersonIdProvider.overrideWithValue('p-ana'),
];

void main() {
  group('Hoja +', () {
    Future<(String, AddKind, Object?)?> openSheet(WidgetTester tester, {String? personId}) async {
      (String, AddKind, Object?)? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: householdOverrides(),
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async => result = await showAppBottomSheet<(String, AddKind, Object?)>(
                    c,
                    builder: (_) => AddSheet(initialPersonId: personId),
                  ),
                  child: const Text('+'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('solo ofrece personas en las que puedes escribir', (tester) async {
      await openSheet(tester);
      expect(find.text('¿Para quién?'), findsOneWidget);
      expect(find.text('Ana Pérez'), findsOneWidget);
      expect(find.text('Lucía Pérez'), findsOneWidget);
      expect(find.text('Rosa Gómez'), findsNothing);
    });

    testWidgets('con una persona elegida muestra los nueve tipos y devuelve la elección', (tester) async {
      (String, AddKind, Object?)? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: householdOverrides(),
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async => result = await showAppBottomSheet<(String, AddKind, Object?)>(
                    c,
                    builder: (_) => const AddSheet(initialPersonId: 'p-lucia'),
                  ),
                  child: const Text('+'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      expect(find.text('¿Para quién?'), findsNothing);
      expect(find.text('Lucía Pérez'), findsOneWidget);
      for (final kind in AddKind.values) {
        expect(find.bySemanticsLabel(kind.label), findsOneWidget);
      }
      await tester.tap(find.bySemanticsLabel('Medicamento'));
      await tester.pumpAndSettle();
      expect(result?.$1, 'p-lucia');
      expect(result?.$2, AddKind.medication);
    });

    testWidgets('una persona sin permiso de escritura no viene elegida', (tester) async {
      await openSheet(tester, personId: 'p-rosa');
      expect(find.text('¿Para quién?'), findsOneWidget);
    });

    testWidgets('documento pregunta de dónde sale y se puede cambiar de persona', (tester) async {
      await openSheet(tester, personId: 'p-ana');
      await tester.tap(find.bySemanticsLabel('Documento'));
      await tester.pumpAndSettle();
      expect(find.text('Tomar foto'), findsOneWidget);
      expect(find.text('Elegir un PDF'), findsOneWidget);
      await tester.tap(find.text('Cambiar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Para quién?'), findsOneWidget);
      await tester.tap(find.text('Lucía Pérez'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres registrar?'), findsOneWidget);
    });

    test('los tipos clínicos abren el formulario genérico de siempre', () {
      expect(AddKind.medication.recordType?.name, 'medication');
      expect(AddKind.familyHistory.recordType?.name, 'familyHistory');
      expect(AddKind.symptom.recordType, isNull);
      expect(AddKind.values, hasLength(9));
    });
  });

  group('Barra inferior', () {
    late GoRouter router;

    Widget page(String text) => Scaffold(body: Center(child: Text(text)));

    Future<void> pumpShell(WidgetTester tester) async {
      router = GoRouter(
        initialLocation: '/',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, state, shell) => AppShell(shell: shell, personId: state.pathParameters['pid']),
            branches: [
              StatefulShellBranch(
                routes: [GoRoute(path: '/', builder: (_, _) => page('Pantalla Inicio'))],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(path: '/salud', redirect: healthTabRedirect),
                  GoRoute(
                    path: '/persona/:pid',
                    builder: (_, s) => page('Salud de ${s.pathParameters['pid']}'),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [GoRoute(path: '/documentos', builder: (_, _) => page('Pantalla Documentos'))],
              ),
              StatefulShellBranch(
                routes: [GoRoute(path: '/por-revisar', builder: (_, _) => page('Pantalla Por revisar'))],
              ),
            ],
          ),
          GoRoute(
            path: '/persona/:pid/documentos',
            builder: (_, s) => page('Detalle ${s.pathParameters['pid']}'),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: householdOverrides(),
          child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Salud abre tu historia la primera vez y luego la última persona vista', (tester) async {
      await pumpShell(tester);
      expect(find.text('Pantalla Inicio'), findsOneWidget);
      await tester.tap(find.text('Salud'));
      await tester.pumpAndSettle();
      expect(find.text('Salud de p-ana'), findsOneWidget);

      router.go('/persona/p-lucia');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Documentos'));
      await tester.pumpAndSettle();
      expect(find.text('Pantalla Documentos'), findsOneWidget);
      await tester.tap(find.text('Salud'));
      await tester.pumpAndSettle();
      expect(find.text('Salud de p-lucia'), findsOneWidget);
    });

    testWidgets('el detalle se abre encima de la barra y al volver sigue la pestaña', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text('Documentos'));
      await tester.pumpAndSettle();
      router.push('/persona/p-lucia/documentos');
      await tester.pumpAndSettle();
      expect(find.text('Detalle p-lucia'), findsOneWidget);
      expect(find.byType(AppNavigationBar), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Pantalla Documentos'), findsOneWidget);
    });

    testWidgets('el + abre la hoja con la persona que estás viendo', (tester) async {
      await pumpShell(tester);
      router.go('/persona/p-lucia');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Registrar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres registrar?'), findsOneWidget);
      expect(find.text('Lucía Pérez'), findsOneWidget);
    });

    testWidgets('el interruptor de diseño anterior empieza apagado', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(legacyDesignProvider), isFalse);
      container.read(legacyDesignProvider.notifier).set(true);
      expect(container.read(legacyDesignProvider), isTrue);
    });
  });
}
