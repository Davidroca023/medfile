import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medfile/core/design/components/proposal_card.dart';
import 'package:medfile/core/design/components/record_tile.dart';

Widget app(Widget child) => MaterialApp(home: Scaffold(body: ListView(children: [child])));

void main() {
  group('RecordTile', () {
    testWidgets('arma la línea secundaria con el estado primero y omite partes vacías', (tester) async {
      var taps = 0;
      await tester.pumpWidget(app(RecordTile(
        icon: Icons.sick_outlined,
        title: 'Tos',
        statusLabel: 'Grave',
        subtitleParts: const ['desde 1/12/2026', '', 'en curso'],
        onTap: () => taps++,
      )));
      expect(find.text('Tos'), findsOneWidget);
      expect(find.text('Grave · desde 1/12/2026 · en curso'), findsOneWidget);
      expect(find.byIcon(Icons.sick_outlined), findsOneWidget);
      await tester.tap(find.text('Tos'));
      expect(taps, 1);
    });

    testWidgets('sin línea secundaria si no hay partes', (tester) async {
      await tester.pumpWidget(app(const RecordTile(title: 'Penicilina', icon: Icons.warning_amber)));
      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(tile.subtitle, isNull);
      expect(tile.trailing, isNull);
    });

    testWidgets('documento sensible y con adjunto: iconos con etiqueta accesible', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app(RecordTile(
        title: 'Nota de psicología',
        icon: Icons.image_outlined,
        sensitive: true,
        hasAttachment: true,
        trailing: TextButton(onPressed: () {}, child: const Text('Restaurar')),
      )));
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.byIcon(Icons.attach_file), findsOneWidget);
      expect(find.text('Restaurar'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Documento sensible')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Con documento de soporte')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('leading propio reemplaza al icono (nota de voz)', (tester) async {
      await tester.pumpWidget(app(RecordTile(
        title: 'Nota de voz',
        icon: Icons.sick_outlined,
        leading: IconButton(tooltip: 'Escuchar nota de voz', onPressed: () {}, icon: const Icon(Icons.play_circle_outline)),
      )));
      expect(find.byIcon(Icons.play_circle_outline), findsOneWidget);
      expect(find.byIcon(Icons.sick_outlined), findsNothing);
    });
  });

  group('ProposalCard', () {
    Future<List<String>> pump(WidgetTester tester, {bool imported = false, bool busy = false}) async {
      final calls = <String>[];
      await tester.pumpWidget(app(ProposalCard(
        kindLabel: 'Alergia',
        imported: imported,
        title: 'Penicilina',
        summary: 'Ronchas · Grave',
        origin: imported ? 'historia.json' : 'Examen de sangre',
        busy: busy,
        onConfirm: () => calls.add('confirmar'),
        onEdit: () => calls.add('corregir'),
        onDiscard: () => calls.add('descartar'),
      )));
      return calls;
    }

    testWidgets('IA: muestra fuente, dato, origen y las tres acciones en la tarjeta', (tester) async {
      final calls = await pump(tester);
      expect(find.text('Alergia · propuesto por IA'), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome_outlined), findsOneWidget);
      expect(find.text('Penicilina'), findsOneWidget);
      expect(find.text('Ronchas · Grave'), findsOneWidget);
      expect(find.text('De: Examen de sangre'), findsOneWidget);
      await tester.tap(find.text('Confirmar'));
      await tester.tap(find.text('Corregir'));
      await tester.tap(find.text('Descartar'));
      expect(calls, ['confirmar', 'corregir', 'descartar']);
    });

    testWidgets('importación FHIR: fuente y archivo', (tester) async {
      await pump(tester, imported: true);
      expect(find.text('Alergia · importado'), findsOneWidget);
      expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
      expect(find.text('Archivo: historia.json'), findsOneWidget);
    });

    testWidgets('mientras guarda, las acciones se desactivan', (tester) async {
      final calls = await pump(tester, busy: true);
      await tester.tap(find.text('Corregir'));
      await tester.tap(find.text('Descartar'));
      expect(calls, isEmpty);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('accesibilidad: la tarjeta se anuncia con tipo y fuente; cada botón nombra el dato', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      expect(find.bySemanticsLabel(RegExp('Alergia, propuesto por IA')), findsOneWidget);
      expect(find.bySemanticsLabel('Confirmar Penicilina'), findsOneWidget);
      expect(find.bySemanticsLabel('Corregir Penicilina antes de guardar'), findsOneWidget);
      expect(find.bySemanticsLabel('Descartar Penicilina'), findsOneWidget);
      handle.dispose();
    });
  });
}
