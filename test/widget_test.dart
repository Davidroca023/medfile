import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/core/flavor.dart';
import 'package:medfile/main.dart';

void main() {
  test('Flavor.fromName usa dev por defecto', () {
    expect(Flavor.fromName('prod'), Flavor.prod);
    expect(Flavor.fromName('dev'), Flavor.dev);
    expect(Flavor.fromName(null), Flavor.dev);
  });

  testWidgets('La pantalla muestra el ambiente', (tester) async {
    await tester.pumpWidget(const MedFileApp(flavor: Flavor.dev));

    expect(find.text('Ambiente: dev'), findsOneWidget);
  });
}
