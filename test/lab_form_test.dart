import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medfile/features/labs/data/lab_repository.dart';
import 'package:medfile/features/labs/domain/lab.dart';
import 'package:medfile/features/labs/presentation/lab_form_page.dart';
import 'package:medfile/features/labs/presentation/lab_providers.dart';

class FakeLabRepository implements LabRepository {
  final saved = <(String, NewLabResult)>[];

  @override
  Future<void> addManual(String personId, NewLabResult r) async => saved.add((personId, r));

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<FakeLabRepository> pump(WidgetTester tester, {String? name, String? unit}) async {
  final repo = FakeLabRepository();
  await tester.pumpWidget(ProviderScope(
    overrides: [labRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(home: LabFormPage(personId: 'p1', name: name, unit: unit)),
  ));
  return repo;
}

Finder field(String label) => find.widgetWithText(TextField, label);

void main() {
  testWidgets('guarda un resultado escrito a mano con valor, unidad y rango', (tester) async {
    final repo = await pump(tester);
    await tester.enterText(field('Examen *'), 'Glucosa');
    await tester.enterText(field('Valor *'), '92');
    await tester.enterText(field('Unidad'), 'mg/dL');
    await tester.enterText(field('Rango de referencia: mínimo (opcional)'), '70');
    await tester.enterText(field('Rango de referencia: máximo (opcional)'), '100');
    await tester.scrollUntilVisible(find.text('Guardar'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Guardar'));
    await tester.pump();

    expect(repo.saved, hasLength(1));
    final (pid, r) = repo.saved.single;
    expect(pid, 'p1');
    expect((r.name, r.value, r.unit, r.refLow, r.refHigh), ('Glucosa', 92.0, 'mg/dL', 70.0, 100.0));
  });

  testWidgets('sin valor muestra el error y no guarda', (tester) async {
    final repo = await pump(tester, name: 'Glucosa', unit: 'mg/dL');
    expect(find.text('Glucosa'), findsOneWidget); // viene del examen abierto
    await tester.scrollUntilVisible(find.text('Guardar'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(find.text('Escribe el valor del resultado.'), findsOneWidget);
    expect(repo.saved, isEmpty);
  });
}
