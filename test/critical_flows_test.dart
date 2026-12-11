import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/features/share/domain/share_link.dart';
import 'package:medfile/features/share/presentation/share_page.dart';

import 'health_page_test.dart' as h;

/// Flujos críticos de punta a punta con repositorios falsos (Fase 8.2). Solo datos ficticios.
class _FakeShare implements ShareRepository {
  final created = <NewShareLink>[];

  @override
  Future<String> create(String personId, NewShareLink link) async {
    created.add(link);
    return 'token-ficticio';
  }

  @override
  Stream<List<ShareLinkInfo>> watch(String personId) => Stream.value(const []);

  @override
  Future<void> revoke(String personId, String linkId) async {}
}

void main() {
  testWidgets('Compartir con el médico: por defecto excluye lo sensible y el token va tras el #', (
    tester,
  ) async {
    final share = _FakeShare();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...h.overrides(), shareRepositoryProvider.overrideWithValue(share)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const SharePage(personId: 'p-ana'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nuevo enlace'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Crear enlace'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Crear enlace'));
    await tester.pumpAndSettle();

    // Invariante 7: los documentos de sensibilidad alta no se comparten salvo que se pida.
    expect(share.created.single.includeSensitive, isFalse);
    expect(find.text('Enlace listo'), findsOneWidget);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(find.text('Copiar'));
    await tester.pumpAndSettle();
    // El token va en el fragmento (#): no queda en los registros de ningún servidor.
    expect(copied, endsWith('/#token-ficticio'));
  });
}
