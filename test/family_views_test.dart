import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/features/ai/presentation/family_review_page.dart';
import 'package:medfile/features/documents/domain/medical_document.dart';
import 'package:medfile/features/documents/presentation/family_documents_page.dart';
import 'package:medfile/features/health/presentation/health_page.dart';
import 'package:medfile/features/household/presentation/person_access_page.dart';

import 'health_page_test.dart' as h;

// Datos ficticios.
MedicalDocument doc(
  String pid,
  String id,
  String title,
  String category,
  DateTime date, {
  DateTime? deletedAt,
}) => MedicalDocument(
  id: id,
  personId: pid,
  title: title,
  category: category,
  examDate: date,
  status: DocumentStatus.ready,
  files: const [],
  deletedAt: deletedAt,
);

final docs = {
  'p-ana': [doc('p-ana', 'd1', 'Hemograma control', 'laboratorio', DateTime(2026, 3, 1))],
  'p-lucia': [
    doc('p-lucia', 'd2', 'Radiografía de tórax', 'imagenes', DateTime(2026, 5, 1)),
    doc(
      'p-lucia',
      'd3',
      'Documento borrado',
      'laboratorio',
      DateTime(2026, 4, 1),
      deletedAt: DateTime(2026, 6, 1),
    ),
  ],
  // p-tio no es legible: aunque tuviera documentos, no se consultan.
  'p-tio': [doc('p-tio', 'd4', 'No debe verse', 'laboratorio', DateTime(2026, 1, 1))],
};

Future<void> pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: h.overrides(docs: docs),
      child: MaterialApp(theme: AppTheme.light, home: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Documentos junta a la familia legible, más reciente primero, sin la papelera', (tester) async {
    await pump(tester, const FamilyDocumentsPage());
    expect(find.text('Radiografía de tórax'), findsOneWidget);
    expect(find.text('Hemograma control'), findsOneWidget);
    expect(find.text('Documento borrado'), findsNothing);
    expect(find.text('No debe verse'), findsNothing);
    final y1 = tester.getTopLeft(find.text('Radiografía de tórax')).dy;
    final y2 = tester.getTopLeft(find.text('Hemograma control')).dy;
    expect(y1, lessThan(y2));
    // Sin persona elegida no hay papelera (es por persona).
    expect(find.byTooltip('Ver papelera'), findsNothing);
  });

  testWidgets('Documentos filtra por persona y por búsqueda', (tester) async {
    await pump(tester, const FamilyDocumentsPage());
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ana'));
    await tester.pumpAndSettle();
    expect(find.text('Radiografía de tórax'), findsNothing);
    expect(find.text('Hemograma control'), findsOneWidget);
    expect(find.byTooltip('Ver papelera'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Todos'));
    await tester.enterText(find.byType(TextField), 'radiografia');
    await tester.pumpAndSettle();
    expect(find.text('Radiografía de tórax'), findsOneWidget);
    expect(find.text('Hemograma control'), findsNothing);
  });

  testWidgets('Por revisar agrupa lo pendiente por persona', (tester) async {
    await pump(tester, const FamilyReviewPage());
    expect(find.text('Lucía Pérez'), findsOneWidget);
    expect(find.text('1 pendiente'), findsOneWidget);
    // Ana no tiene pendientes: no aparece su grupo.
    expect(find.text('Ana Pérez'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('TalkBack (Fase 4.6): lo tocable tiene nombre y mide al menos 48 dp', () {
    for (final (name, page) in [
      ('Salud', const HealthPage(personId: 'p-lucia')),
      ('Acceso', const PersonAccessPage(personId: 'p-ana')),
      ('Documentos', const FamilyDocumentsPage()),
      ('Por revisar', const FamilyReviewPage()),
    ]) {
      testWidgets(name, (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, page);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        handle.dispose();
      });
    }
  });
}
