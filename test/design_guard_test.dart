import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/design.dart';

/// Guardas del sistema de diseño (Fase 3.3): las pantallas leen colores, tamaños e iconos del
/// sistema de diseño, nunca valores escritos a mano.
void main() {
  // El PDF de exportación tiene su propia paleta de impresión (paquete pdf, no Flutter).
  const exempt = {'lib/features/export/presentation/export_pdf.dart'};

  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .map((f) => f.path.replaceAll(r'\', '/'))
      .where((p) => !p.startsWith('lib/core/design/') && !exempt.contains(p))
      .toList();

  final rules = <String, RegExp>{
    'colores de Material escritos a mano (Colors.x)': RegExp(r'(?<![A-Za-z])Colors\.(?!transparent)[a-z]'),
    'colores hexadecimales (Color(0x…))': RegExp(r'Color\(0x'),
    'tamaños de letra escritos a mano (fontSize)': RegExp(r'fontSize'),
    'iconos de Material Icons en vez de Material Symbols (Icons.x)': RegExp(r'(?<![A-Za-z])Icons\.[a-z]'),
  };

  rules.forEach((what, pattern) {
    test('ninguna pantalla usa $what', () {
      final hits = [
        for (final path in files)
          for (final (i, line) in File(path).readAsLinesSync().indexed)
            if (pattern.hasMatch(line)) '$path:${i + 1}: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });

  testWidgets('InlineError usa el color de error y se anuncia', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: InlineError('No se pudo guardar')),
    ));
    final text = tester.widget<Text>(find.text('No se pudo guardar'));
    expect(text.style?.color, AppColorSchemes.light.error);
    expect(
      find.semantics.byPredicate((n) => n.flagsCollection.isLiveRegion && n.label == 'No se pudo guardar'),
      findsOne,
    );
    handle.dispose();
  });
}
