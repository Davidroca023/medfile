import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/design.dart';
import 'package:medfile/core/design/gallery_page.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Monta un componente con el tema MyHealth, en claro u oscuro y con texto escalado.
Future<void> pump(WidgetTester tester, Widget child, {bool dark = false, double textScale = 1}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale), size: const Size(400, 800)),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  group('AppButton', () {
    testWidgets('principal: toca, mide 48 dp y tiene etiqueta', (tester) async {
      var taps = 0;
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        Center(
          child: AppButton(label: 'Guardar', onPressed: () => taps++),
        ),
      );
      await tester.tap(find.text('Guardar'));
      expect(taps, 1);
      expect(tester.getSize(find.byType(FilledButton)).height, greaterThanOrEqualTo(48));
      expect(find.bySemanticsLabel('Guardar'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('ocupado: no repite la acción y anuncia "Procesando"', (tester) async {
      var taps = 0;
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        Center(
          child: AppButton(label: 'Guardar', busy: true, onPressed: () => taps++),
        ),
      );
      await tester.tap(find.text('Guardar'));
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.getSemantics(find.text('Guardar')).hint, 'Procesando');
      handle.dispose();
    });

    testWidgets('destructivo usa el color de error del tema', (tester) async {
      await pump(
        tester,
        Center(
          child: AppButton(label: 'Eliminar', variant: AppButtonVariant.destructive, onPressed: () {}),
        ),
      );
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final bg = button.style!.backgroundColor!.resolve({});
      expect(bg, AppColorSchemes.light.error);
    });

    testWidgets('secundario y texto usan sus botones de Material', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            AppButton(label: 'Cancelar', variant: AppButtonVariant.secondary, onPressed: () {}),
            AppButton(
              label: 'Omitir',
              variant: AppButtonVariant.text,
              icon: Symbols.skip_next,
              onPressed: () {},
            ),
          ],
        ),
      );
      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(find.byType(TextButton), findsOneWidget);
    });
  });

  group('AppTextField', () {
    testWidgets('marca obligatorio y valida', (tester) async {
      final key = GlobalKey<FormState>();
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        Form(
          key: key,
          child: AppTextField(
            label: 'Nombre',
            required: true,
            validator: (v) => (v ?? '').isEmpty ? 'Escribe el nombre' : null,
          ),
        ),
      );
      expect(find.text('Nombre *'), findsOneWidget);
      expect(key.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Escribe el nombre'), findsOneWidget);
      final node = tester.getSemantics(find.byType(EditableText));
      expect(node.label, 'Nombre');
      expect(node.hint, contains('Obligatorio'));
      handle.dispose();
    });
  });

  group('StatusChip', () {
    testWidgets('lee "Estado: …" y usa el tono de estado', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        const Center(
          child: StatusChip(label: 'Grave', kind: StatusKind.error),
        ),
      );
      expect(find.bySemanticsLabel('Estado: Grave'), findsOneWidget);
      final text = tester.widget<Text>(find.text('Grave'));
      expect(text.style?.color, AppStatusColors.light.error.onContainer);
      handle.dispose();
    });
  });

  group('SectionHeader', () {
    testWidgets('es encabezado y su acción funciona', (tester) async {
      var taps = 0;
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        SectionHeader(title: 'Medicamentos', actionLabel: 'Ver todo', onAction: () => taps++),
      );
      expect(tester.getSemantics(find.text('Medicamentos')).flagsCollection.isHeader, isTrue);
      await tester.tap(find.text('Ver todo'));
      expect(taps, 1);
      handle.dispose();
    });
  });

  group('Estados', () {
    testWidgets('EmptyState muestra título, mensaje y acción', (tester) async {
      var taps = 0;
      await pump(
        tester,
        EmptyState(
          title: 'Sin medicamentos',
          message: 'Agrega el primero con el botón +',
          actionLabel: 'Agregar',
          onAction: () => taps++,
        ),
      );
      expect(find.text('Sin medicamentos'), findsOneWidget);
      expect(find.text('Agrega el primero con el botón +'), findsOneWidget);
      await tester.tap(find.text('Agregar'));
      expect(taps, 1);
    });

    testWidgets('ErrorState anuncia el error y reintenta', (tester) async {
      var retries = 0;
      final handle = tester.ensureSemantics();
      await pump(tester, ErrorState(message: 'No se pudo cargar', onRetry: () => retries++));
      expect(find.semantics.byPredicate((n) => n.flagsCollection.isLiveRegion), findsOne);
      await tester.tap(find.text('Reintentar'));
      expect(retries, 1);
      handle.dispose();
    });

    testWidgets('LoadingState dice qué está pasando', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const LoadingState(message: 'Leyendo el documento…'));
      expect(find.bySemanticsLabel('Leyendo el documento…'), findsOneWidget);
      await pump(tester, const LoadingState());
      expect(find.bySemanticsLabel('Cargando'), findsOneWidget);
      handle.dispose();
    });
  });

  group('PersonCard', () {
    test('iniciales', () {
      expect(PersonCard.initialsOf('Lucía Pérez Gómez'), 'LP');
      expect(PersonCard.initialsOf('  tomás '), 'T');
      expect(PersonCard.initialsOf(''), '?');
    });

    testWidgets('se lee como una sola unidad con nombre, contexto y etiquetas', (tester) async {
      var taps = 0;
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        PersonCard(
          name: 'Lucía Pérez',
          subtitle: '4 años · Hija',
          tags: const [StatusChip(label: 'Menor', kind: StatusKind.info)],
          selected: true,
          onTap: () => taps++,
        ),
      );
      expect(find.bySemanticsLabel('Lucía Pérez, 4 años · Hija, Menor'), findsOneWidget);
      await tester.tap(find.text('Lucía Pérez'));
      expect(taps, 1);
      expect(tester.getSize(find.byType(PersonCard)).height, greaterThanOrEqualTo(48));
      handle.dispose();
    });
  });

  group('PersonAvatar', () {
    testWidgets('usa el color de la persona y es decorativo', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const Center(child: PersonAvatar(name: 'Tomás Pérez', colorIndex: 2)));
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundColor, BrandColors.coral);
      expect(find.text('TP'), findsOneWidget);
      expect(find.bySemanticsLabel('TP'), findsNothing);
      handle.dispose();
    });
  });

  group('AiSuggestBadge', () {
    testWidgets('dice que es una sugerencia sin confirmar', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const Center(child: AiSuggestBadge()));
      expect(find.text('IA sugiere'), findsOneWidget);
      expect(find.bySemanticsLabel('Sugerencia de IA, sin confirmar'), findsOneWidget);
      handle.dispose();
    });
  });

  group('AppNavigationBar', () {
    const destinations = [
      AppNavDestination(icon: Symbols.home, label: 'Inicio'),
      AppNavDestination(icon: Symbols.favorite, label: 'Salud'),
      AppNavDestination(icon: Symbols.folder, label: 'Documentos'),
      AppNavDestination(icon: Symbols.fact_check, label: 'Por revisar', badgeCount: 3),
    ];

    Future<void> pumpBar(
      WidgetTester tester, {
      required int selected,
      ValueChanged<int>? onSelected,
      VoidCallback? onAdd,
    }) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          bottomNavigationBar: AppNavigationBar(
            destinations: destinations,
            selectedIndex: selected,
            onSelected: onSelected ?? (_) {},
            onAdd: onAdd,
          ),
        ),
      ),
    );

    testWidgets('el + llama a onAdd y no cambia de pestaña; los índices omiten el +', (tester) async {
      var adds = 0;
      int? selected;
      final handle = tester.ensureSemantics();
      await pumpBar(tester, selected: 2, onSelected: (i) => selected = i, onAdd: () => adds++);
      expect(find.byTooltip('Agregar'), findsOneWidget);
      expect(tester.getSemantics(find.text('Documentos')).flagsCollection.isSelected, Tristate.isTrue);
      await tester.tap(find.byTooltip('Agregar'));
      expect(adds, 1);
      expect(selected, isNull);
      await tester.tap(find.text('Por revisar'));
      expect(selected, 3);
      await tester.tap(find.text('Salud'));
      expect(selected, 1);
      expect(find.text('3'), findsOneWidget); // insignia de pendientes
      expect(find.bySemanticsLabel('Por revisar, 3 pendientes'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('sin + funciona como barra normal', (tester) async {
      int? selected;
      await pumpBar(tester, selected: 0, onSelected: (i) => selected = i);
      expect(find.byTooltip('Agregar'), findsNothing);
      await tester.tap(find.text('Documentos'));
      expect(selected, 2);
    });

    testWidgets('en 360 dp cada destino mide al menos 48 dp y las etiquetas van en una línea', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await pumpBar(tester, selected: 0, onAdd: () {});
      for (final label in ['Inicio', 'Salud', 'Documentos', 'Por revisar']) {
        final size = tester.getSize(find.text(label));
        expect(size.height, lessThan(24), reason: '$label no debe partirse en dos líneas');
      }
      expect(tester.getSize(find.byType(AppNavigationBar)).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });
  });

  group('Hoja inferior', () {
    testWidgets('muestra el título y devuelve el valor elegido', (tester) async {
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () async {
                  result = await showAppBottomSheet<String>(
                    c,
                    title: '¿Para quién?',
                    builder: (ctx) =>
                        ListTile(title: const Text('Lucía'), onTap: () => Navigator.pop(ctx, 'lucia')),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('¿Para quién?'), findsOneWidget);
      await tester.tap(find.text('Lucía'));
      await tester.pumpAndSettle();
      expect(result, 'lucia');
    });
  });

  group('Diálogo de confirmación', () {
    testWidgets('destructivo pinta el botón con el color de error', (tester) async {
      await pump(
        tester,
        const ConfirmDialog(title: '¿Eliminar?', confirmLabel: 'Eliminar', destructive: true),
      );
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.style!.backgroundColor!.resolve({}), AppColorSchemes.light.error);
    });
  });

  group('Texto grande y modo oscuro', () {
    final samples = <String, Widget>{
      'AppButton': AppButton(label: 'Guardar cambios', icon: Symbols.save, expand: true, onPressed: () {}),
      'StatusChip': const StatusChip(label: 'Vence pronto', kind: StatusKind.warning, icon: Symbols.schedule),
      'PersonCard': PersonCard(
        name: 'Lucía Pérez Gómez',
        subtitle: '4 años · Hija',
        tags: const [StatusChip(label: 'Menor', kind: StatusKind.info)],
        onTap: () {},
      ),
      'SectionHeader': SectionHeader(title: 'Últimos documentos', actionLabel: 'Ver todo', onAction: () {}),
      'EmptyState': EmptyState(
        title: 'Sin documentos',
        message: 'Sube el primero',
        actionLabel: 'Subir',
        onAction: () {},
      ),
      'ErrorState': ErrorState(message: 'No se pudo cargar', onRetry: () {}),
      'RecordTile': const RecordTile(
        title: 'Amoxicilina 500 mg',
        icon: Symbols.medication,
        statusLabel: 'Activo',
        subtitleParts: ['cada 8 horas', 'desde el 1 dic'],
        sensitive: true,
        hasAttachment: true,
      ),
      'AiSuggestBadge': const AiSuggestBadge(),
    };
    for (final dark in [false, true]) {
      samples.forEach((name, widget) {
        testWidgets('$name con texto al 200 % ${dark ? 'en oscuro' : 'en claro'} no se desborda', (
          tester,
        ) async {
          await pump(
            tester,
            SingleChildScrollView(
              child: Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: widget),
            ),
            dark: dark,
            textScale: 2,
          );
          expect(tester.takeException(), isNull);
        });
      });
    }
  });

  testWidgets('la galería se arma completa en claro y oscuro', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: const DesignGalleryPage(),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Galería de diseño'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Elegir fecha'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
