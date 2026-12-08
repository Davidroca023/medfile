import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/core/router.dart';
import 'package:medfile/features/ai/presentation/ai_providers.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/household/presentation/create_household_page.dart';
import 'package:medfile/features/household/presentation/household_providers.dart';
import 'package:medfile/features/onboarding/presentation/onboarding.dart';

class _NoInvitations implements HouseholdRepository {
  @override
  Future<int> acceptInvitations() async => 0;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('primer uso: redirección', () {
    String? go(String loc, {bool welcomeAi = false}) => resolveRedirect(
      location: loc,
      authKnown: true,
      signedIn: true,
      locked: false,
      hasHousehold: true,
      welcomeAi: welcomeAi,
    );

    test('recién creado el núcleo, va al paso de la IA', () {
      expect(go(Routes.createHousehold, welcomeAi: true), Routes.welcomeAi);
      expect(go(Routes.loading, welcomeAi: true), Routes.welcomeAi);
      expect(go(Routes.welcomeAi, welcomeAi: true), isNull);
    });

    test('quien entra por invitación o vuelve a abrir la app va al inicio', () {
      expect(go(Routes.createHousehold), Routes.home);
      expect(go(Routes.loading), Routes.home);
    });

    test('sin núcleo, el paso de la IA no se puede abrir', () {
      expect(
        resolveRedirect(
          location: Routes.welcomeAi,
          authKnown: true,
          signedIn: true,
          locked: false,
          hasHousehold: false,
          welcomeAi: true,
        ),
        Routes.createHousehold,
      );
    });
  });

  testWidgets('pasos 1 y 2: bienvenida y luego crear el núcleo, con regreso', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [householdRepositoryProvider.overrideWithValue(_NoInvitations())],
        child: MaterialApp(theme: AppTheme.light, home: const CreateHouseholdPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    expect(find.text('Quién lo ve'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Empezar'), 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empezar'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    expect(find.text('Crea tu núcleo familiar'), findsOneWidget);

    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 1 de 3'), findsOneWidget);
  });

  testWidgets('paso 3: la IA es opcional y "Ahora no" lleva al inicio', (tester) async {
    final container = ProviderContainer(
      overrides: [aiEnabledProvider.overrideWith((ref) => Stream.value(false))],
    );
    addTearDown(container.dispose);
    container.read(welcomeAiPendingProvider.notifier).set(true);
    final router = GoRouter(
      initialLocation: Routes.welcomeAi,
      routes: [
        GoRoute(path: Routes.welcomeAi, builder: (_, _) => const WelcomeAiPage()),
        GoRoute(path: Routes.home, builder: (_, _) => const Text('Inicio')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Paso 3 de 3'), findsOneWidget);
    expect(find.text('Ver condiciones y activar'), findsOneWidget);

    await tester.ensureVisible(find.text('Ahora no, ir al inicio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahora no, ir al inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Inicio'), findsOneWidget);
    expect(container.read(welcomeAiPendingProvider), isFalse);
  });
}
