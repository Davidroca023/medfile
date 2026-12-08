// Tests de flujo con la app completa (Fase 4.7): el router real, la barra inferior y las pantallas
// nuevas, con datos ficticios y sin Firebase. Cubren los caminos principales de punta a punta.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/core/router.dart';
import 'package:medfile/features/auth/presentation/auth_providers.dart';
import 'package:medfile/features/household/presentation/household_providers.dart';
import 'package:medfile/features/household/presentation/person_detail_page.dart';
import 'package:medfile/features/identity/presentation/identity_providers.dart';
import 'package:medfile/features/notifications/push_service.dart';
import 'package:medfile/features/shell/presentation/shell_providers.dart';

import 'family_views_test.dart' as f;
import 'health_page_test.dart' as h;

class _Unlocked extends AppLockController {
  @override
  bool build() => false;
}

Future<ProviderContainer> pumpApp(WidgetTester tester, {bool ai = false}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      ...h.overrides(docs: f.docs, ai: ai),
      appLockProvider.overrideWith(_Unlocked.new),
      myPersonIdProvider.overrideWithValue('p-ana'),
      pendingInvitationsProvider.overrideWith((ref) => Stream.value(const {})),
      pushRegistrationProvider.overrideWith((ref) async {}),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, _) =>
            MaterialApp.router(theme: AppTheme.light, routerConfig: ref.watch(routerProvider)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Finder scrollable() => find.byType(Scrollable).first;

void main() {
  testWidgets('1. Inicio → Salud de una persona → Acceso → volver', (tester) async {
    await pumpApp(tester);
    expect(find.text('Hola, Ana'), findsOneWidget);
    await tester.tap(find.text('Lucía Pérez'));
    await tester.pumpAndSettle();
    expect(find.text('Alergia grave: Maní'), findsOneWidget);
    expect(find.text('De un vistazo'), findsOneWidget);

    await tester.tap(find.byTooltip('Acceso'));
    await tester.pumpAndSettle();
    expect(find.text('Quién tiene acceso'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('De un vistazo'), findsOneWidget);
  });

  testWidgets('2. Pestaña Salud abre tu historia y el selector cambia de persona', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Salud'));
    await tester.pumpAndSettle();
    expect(find.text('Diagnósticos activos'), findsOneWidget); // adulta: Ana
    await tester.tap(find.bySemanticsLabel(RegExp('Cambiar de persona')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lucía Pérez').last);
    // La curva de la OMS carga su tabla en segundo plano (con su indicador girando): sin pumpAndSettle.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Talla'), findsOneWidget); // menor: Lucía
  });

  testWidgets('3. Botón + → persona → tipo → formulario de siempre', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Registrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lucía Pérez').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medicamento'));
    await tester.pumpAndSettle();
    expect(find.text('Agregar medicamento'), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);
  });

  testWidgets('4. Documentos de la familia → filtrar persona → papelera', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Documentos'));
    await tester.pumpAndSettle();
    expect(find.text('Radiografía de tórax'), findsOneWidget);
    expect(find.text('Hemograma control'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Lucía'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ver papelera'));
    await tester.pumpAndSettle();
    expect(find.text('Papelera'), findsOneWidget);
    expect(find.text('Documento borrado'), findsOneWidget);
  });

  testWidgets('5. Por revisar muestra el contador y lo pendiente por persona', (tester) async {
    await pumpApp(tester);
    expect(find.text('1'), findsOneWidget); // contador en la pestaña
    await tester.tap(find.text('Por revisar'));
    await tester.pumpAndSettle();
    expect(find.text('1 pendiente'), findsOneWidget);
    expect(find.text('Confirmar'), findsOneWidget);
  });

  group('IA apagada (la app funciona igual sin IA)', () {
    testWidgets('el formulario no ofrece leer una foto con IA', (tester) async {
      final c = await pumpApp(tester);
      c.read(routerProvider).push('/persona/p-lucia/registros/allergy/nuevo');
      await tester.pumpAndSettle();
      expect(find.text('Agregar alergia'), findsOneWidget);
      expect(find.text('Llenar desde una foto del resultado'), findsNothing);
    });

    testWidgets('con la IA encendida sí aparece la opción', (tester) async {
      final c = await pumpApp(tester, ai: true);
      c.read(routerProvider).push('/persona/p-lucia/registros/allergy/nuevo');
      await tester.pumpAndSettle();
      expect(find.text('Llenar desde una foto del resultado'), findsOneWidget);
    });
  });

  testWidgets('el interruptor de diseño anterior vuelve a la ficha de siempre', (tester) async {
    final c = await pumpApp(tester);
    c.read(legacyDesignProvider.notifier).set(true);
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/persona/p-ana');
    await tester.pumpAndSettle();
    expect(find.byType(PersonDetailPage), findsOneWidget);
  });
}
