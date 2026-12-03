import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/features/account/domain/my_data.dart';

void main() {
  test('nombres seguros para el .zip', () {
    expect(safeFileName('Ana María Ficticia'), 'Ana_Maria_Ficticia');
    expect(safeFileName('  ../Hemograma: 2026/05 '), 'Hemograma_2026_05');
    expect(safeFileName('***'), 'sin_nombre');
    expect(safeFileName('a' * 100, max: 10), 'aaaaaaaaaa');
  });

  test('no repite nombres dentro de una carpeta', () {
    final names = UniqueNames();
    expect([names.take('a.pdf'), names.take('a.pdf'), names.take('a.pdf'), names.take('b')], ['a.pdf', 'a_2.pdf', 'a_3.pdf', 'b']);
  });

  test('extensión por tipo y LEEME', () {
    expect(extensionFor('application/pdf'), 'pdf');
    expect(extensionFor('image/jpeg'), 'jpg');
    expect(extensionFor('algo/raro'), 'bin');
    final t = readmeText(generatedAt: DateTime(2026, 12, 3, 9, 5), people: ['Ana Ficticia'], includesSensitive: true);
    expect(t, contains('2026-12-03 09:05'));
    expect(t, contains('  - Ana Ficticia'));
    expect(t, contains('sensibilidad alta'));
    expect(readmeText(generatedAt: DateTime(2026), people: const [], includesSensitive: false), isNot(contains('sensibilidad alta')));
  });
}
