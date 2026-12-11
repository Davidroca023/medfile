import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Revisión automática "sin datos médicos" en la app (Fase 8.1, D40). Invariante 4: nada de datos
/// médicos en logs, analítica ni Crashlytics. Si falla, se quita el dato; no se amplían las reglas.
void main() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .map((f) => f.path.replaceAll(r'\', '/'))
      .toList();

  List<String> hits(RegExp pattern, {Set<String> except = const {}}) => [
    for (final path in files)
      if (!except.contains(path))
        for (final (i, line) in File(path).readAsLinesSync().indexed)
          if (pattern.hasMatch(line)) '$path:${i + 1}: ${line.trim()}',
  ];

  test('hay código que revisar', () => expect(files.length, greaterThan(50)));

  test('no se usa print ni dart:developer log', () {
    final found = [...hits(RegExp(r'(?<![\w.])print\(')), ...hits(RegExp(r"import 'dart:developer'"))];
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test('debugPrint solo muestra el tipo de error, nunca su mensaje ni datos', () {
    final bad = [
      for (final h in hits(RegExp(r'debugPrint\(')))
        // Cada interpolación debe ser ${algo.runtimeType}.
        if (RegExp(r'\$(\{[^}]*\}|\w+)')
            .allMatches(h.substring(h.indexOf('debugPrint(')))
            .any((m) => !RegExp(r'^\{\w+\.runtimeType\}$').hasMatch(m[1]!)))
          h,
    ];
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('Crashlytics solo se usa en app_protection.dart y siempre con el error saneado', () {
    const allowed = 'lib/core/app_protection.dart';
    final outside = hits(RegExp(r'FirebaseCrashlytics|firebase_crashlytics'), except: {allowed});
    expect(outside, isEmpty, reason: outside.join('\n'));

    final code = File(allowed).readAsStringSync();
    expect(code, isNot(matches(RegExp(r'setUserIdentifier|setCustomKey|\.log\('))));
    final records = RegExp(r'recordError\(([^,]+),').allMatches(code).map((m) => m[1]!.trim()).toList();
    expect(records, isNotEmpty);
    expect(records.every((r) => r.startsWith('SanitizedError(')), isTrue, reason: records.join('\n'));
  });

  test('no hay paquetes de analítica', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      pubspec,
      isNot(matches(RegExp(r'firebase_analytics|google_analytics|mixpanel|amplitude|segment'))),
    );
  });
}
