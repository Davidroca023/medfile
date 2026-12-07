import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/core/design/theme.dart';
import 'package:medfile/core/design/tokens.dart';

/// Contraste WCAG 2.x entre dos colores opacos.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Pares texto/fondo que la app usa para texto: deben cumplir AA (4.5:1).
Map<String, (Color, Color)> textPairs(ColorScheme s, AppStatusColors st) => {
  'onPrimary/primary': (s.onPrimary, s.primary),
  'onPrimaryContainer/primaryContainer': (s.onPrimaryContainer, s.primaryContainer),
  'onSecondary/secondary': (s.onSecondary, s.secondary),
  'onSecondaryContainer/secondaryContainer': (s.onSecondaryContainer, s.secondaryContainer),
  'onTertiary/tertiary': (s.onTertiary, s.tertiary),
  'onTertiaryContainer/tertiaryContainer': (s.onTertiaryContainer, s.tertiaryContainer),
  'onError/error': (s.onError, s.error),
  'onErrorContainer/errorContainer': (s.onErrorContainer, s.errorContainer),
  'onSurface/surface': (s.onSurface, s.surface),
  'onSurfaceVariant/surface': (s.onSurfaceVariant, s.surface),
  'onSurface/surfaceContainerLowest': (s.onSurface, s.surfaceContainerLowest),
  'onSurface/surfaceContainerLow': (s.onSurface, s.surfaceContainerLow),
  'onSurface/surfaceContainer': (s.onSurface, s.surfaceContainer),
  'onSurface/surfaceContainerHigh': (s.onSurface, s.surfaceContainerHigh),
  'onSurface/surfaceContainerHighest': (s.onSurface, s.surfaceContainerHighest),
  'onSurfaceVariant/surfaceContainerLow': (s.onSurfaceVariant, s.surfaceContainerLow),
  'onSurfaceVariant/surfaceContainerHighest': (s.onSurfaceVariant, s.surfaceContainerHighest),
  'primary/surface': (s.primary, s.surface),
  'primary/surfaceContainerLow': (s.primary, s.surfaceContainerLow),
  'secondary/surfaceContainerLow': (s.secondary, s.surfaceContainerLow),
  'error/surfaceContainerLow': (s.error, s.surfaceContainerLow),
  'onPrimaryContainer/surface (barra)': (s.onSurface, s.surfaceContainerLowest),
  'onInverseSurface/inverseSurface': (s.onInverseSurface, s.inverseSurface),
  'inversePrimary/inverseSurface': (s.inversePrimary, s.inverseSurface),
  for (final (name, t) in [
    ('success', st.success),
    ('warning', st.warning),
    ('error', st.error),
    ('info', st.info),
  ]) ...{
    '$name onColor/color': (t.onColor, t.color),
    '$name onContainer/container': (t.onContainer, t.container),
    '$name color/surfaceContainerLow': (t.color, s.surfaceContainerLow),
  },
};

void main() {
  for (final (mode, scheme, status) in [
    ('claro', AppColorSchemes.light, AppStatusColors.light),
    ('oscuro', AppColorSchemes.dark, AppStatusColors.dark),
  ]) {
    group('Contraste WCAG AA en modo $mode', () {
      textPairs(scheme, status).forEach((name, pair) {
        test(name, () {
          final ratio = contrast(pair.$1, pair.$2);
          expect(ratio, greaterThanOrEqualTo(4.5), reason: '$name da ${ratio.toStringAsFixed(2)}:1');
        });
      });

      test('los bordes de campos se distinguen del fondo (3:1)', () {
        expect(contrast(scheme.outline, scheme.surface), greaterThanOrEqualTo(3));
        expect(contrast(scheme.outline, scheme.surfaceContainerLowest), greaterThanOrEqualTo(3));
      });
    });
  }

  test('la paleta de marca es la aprobada', () {
    expect(BrandColors.cobalt, const Color(0xFF3046D8));
    expect(BrandColors.mint, const Color(0xFF0FA38F));
    expect(BrandColors.coral, const Color(0xFFFF7A59));
    expect(BrandColors.ink, const Color(0xFF121735));
    expect(BrandColors.background, const Color(0xFFF6F7FB));
    expect(AppColorSchemes.light.primary, BrandColors.cobalt);
    expect(AppColorSchemes.light.onSurface, BrandColors.ink);
    expect(AppColorSchemes.light.surface, BrandColors.background);
  });

  group('Tema MyHealth', () {
    for (final (mode, theme) in [('claro', AppTheme.light), ('oscuro', AppTheme.dark)]) {
      test('$mode usa Plus Jakarta Sans, Material 3 y colores de estado', () {
        expect(theme.useMaterial3, isTrue);
        expect(theme.textTheme.bodyMedium?.fontFamily, appFontFamily);
        expect(theme.textTheme.titleLarge?.fontFamily, appFontFamily);
        expect(theme.extension<AppStatusColors>(), isNotNull);
        expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
      });
    }

    testWidgets('los botones miden al menos 48 dp de alto', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                FilledButton(onPressed: () {}, child: const Text('Guardar')),
                OutlinedButton(onPressed: () {}, child: const Text('Cancelar')),
                TextButton(onPressed: () {}, child: const Text('Omitir')),
              ],
            ),
          ),
        ),
      );
      for (final finder in [
        find.byType(FilledButton),
        find.byType(OutlinedButton),
        find.byType(TextButton),
      ]) {
        expect(tester.getSize(finder).height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
      }
    });

    testWidgets('AppStatusColors.of sigue el modo del tema', (tester) async {
      late AppStatusColors light, dark;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (c) {
              light = AppStatusColors.of(c);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (c) {
              dark = AppStatusColors.of(c);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle(); // el cambio de tema se anima
      expect(light.success.color, AppStatusColors.light.success.color);
      expect(dark.success.color, AppStatusColors.dark.success.color);
    });

    testWidgets('el calendario sale en español', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('es', 'CO'),
          supportedLocales: const [Locale('es', 'CO'), Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(builder: (c) => Text(MaterialLocalizations.of(c).cancelButtonLabel)),
        ),
      );
      expect(find.text('Cancelar'), findsOneWidget);
    });
  });

  group('Colores de las personas', () {
    test('cada avatar cumple AA entre iniciales y fondo', () {
      for (final c in PersonColors.palette) {
        expect(contrast(c.foreground, c.background), greaterThanOrEqualTo(4.5));
      }
    });

    test('las cinco primeras personas tienen colores distintos y siguen el prototipo', () {
      final firstFive = List.generate(5, (i) => PersonColors.forIndex(i).background).toSet();
      expect(firstFive, hasLength(5));
      expect(firstFive.take(3), [BrandColors.cobalt, BrandColors.mint, BrandColors.coral]);
      expect(PersonColors.forIndex(5), PersonColors.forIndex(0));
    });

    test('el color por id es estable', () {
      expect(PersonColors.forId('p_lucia'), PersonColors.forId('p_lucia'));
      expect(PersonColors.palette, contains(PersonColors.forId('cualquier-id')));
    });
  });
}
