import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/core/firebase_setup.dart';
import 'package:medfile/core/flavor.dart';
import 'package:medfile/main.dart';

void main() {
  test('Flavor.fromName usa dev por defecto', () {
    expect(Flavor.fromName('prod'), Flavor.prod);
    expect(Flavor.fromName('dev'), Flavor.dev);
    expect(Flavor.fromName(null), Flavor.dev);
  });

  test('Cada flavor apunta a su proyecto Firebase', () {
    expect(firebaseOptionsFor(Flavor.dev).projectId, 'medfile-dev');
    expect(firebaseOptionsFor(Flavor.prod).projectId, 'medfile-prod');
  });

  testWidgets('La pantalla muestra ambiente y proyecto', (tester) async {
    await tester.pumpWidget(const MedFileApp(
      flavor: Flavor.dev,
      firebaseProjectId: 'medfile-dev',
    ));

    expect(find.text('Ambiente: dev'), findsOneWidget);
    expect(find.text('Firebase: medfile-dev'), findsOneWidget);
  });
}
