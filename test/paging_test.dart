import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/features/documents/presentation/documents_page.dart';
import 'package:medfile/features/timeline/presentation/timeline_page.dart';

import 'family_views_test.dart' show doc;
import 'health_page_test.dart' as h;

// 500 documentos ficticios, del más reciente (n.º 0) al más antiguo (n.º 499).
final _many = {
  'p-ana': [
    for (var i = 0; i < 500; i++)
      doc(
        'p-ana',
        'd$i',
        'Examen ficticio $i',
        'laboratorio',
        DateTime(2026, 12, 1).subtract(Duration(days: i)),
      ),
  ],
};

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: h.overrides(docs: _many),
      child: MaterialApp(theme: AppTheme.light, home: child),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollToMore(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(find.text(label), 600, scrollable: find.byType(Scrollable).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('PagedListView muestra una página y luego la siguiente', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: PagedListView(
            itemCount: 120,
            leading: const [Text('Encabezado')],
            itemBuilder: (_, i) => SizedBox(height: 40, child: Text('Fila $i')),
          ),
        ),
      ),
    );
    expect(find.text('Encabezado'), findsOneWidget);
    await _scrollToMore(tester, 'Ver más (quedan 70)');
    expect(find.text('Fila 50'), findsNothing);
    await tester.tap(find.text('Ver más (quedan 70)'));
    await tester.pumpAndSettle();
    await _scrollToMore(tester, 'Ver más (quedan 20)');
    expect(find.text('Fila 99'), findsOneWidget);
    await tester.tap(find.text('Ver más (quedan 20)'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Fila 119'), 600, scrollable: find.byType(Scrollable).last);
    expect(find.textContaining('Ver más'), findsNothing);
  });

  testWidgets('Documentos con 500 registros: 50 por página y la búsqueda ve todos', (tester) async {
    await _pump(tester, const DocumentsPage(personId: 'p-ana'));
    expect(find.text('Examen ficticio 0'), findsOneWidget);
    await _scrollToMore(tester, 'Ver más (quedan 450)');
    expect(find.text('Examen ficticio 50'), findsNothing);

    // El más antiguo no está en la primera página, pero la búsqueda lo encuentra.
    await tester.enterText(find.byType(TextField).first, 'ficticio 499');
    await tester.pumpAndSettle();
    expect(find.text('Examen ficticio 499'), findsOneWidget);
    expect(find.textContaining('Ver más'), findsNothing);
  });

  testWidgets('Línea de tiempo con 500 registros: 50 por página con encabezados de mes', (tester) async {
    await _pump(tester, const TimelinePage(personId: 'p-ana'));
    expect(find.text('Diciembre de 2026'), findsOneWidget);
    await _scrollToMore(tester, 'Ver más (quedan 450)');
    await tester.tap(find.text('Ver más (quedan 450)'));
    await tester.pumpAndSettle();
    await _scrollToMore(tester, 'Ver más (quedan 400)');
  });
}
