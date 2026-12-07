import 'package:material_ui/material_ui.dart';

/// Tokens del sistema de diseño MyHealth (Fase 3, D31).
///
/// Es el único lugar con valores de color, espaciado, radio y elevación. Las pantallas no usan
/// estos valores directamente: leen el tema (`Theme.of(context).colorScheme`, `textTheme`,
/// `AppStatusColors.of(context)`) o las constantes de espaciado y radio de este archivo.
///
/// Cada par texto/fondo cumple WCAG AA (4.5:1); lo verifica `test/design_tokens_test.dart`.
abstract final class BrandColors {
  /// Paleta Lazo aprobada el 7 de diciembre de 2026.
  static const cobalt = Color(0xFF3046D8);
  static const mint = Color(0xFF0FA38F);
  static const coral = Color(0xFFFF7A59);
  static const ink = Color(0xFF121735);
  static const background = Color(0xFFF6F7FB);

  /// Menta oscurecida para texto e iconos sobre blanco: la menta de marca da 3.2:1 y no
  /// alcanza AA en texto pequeño.
  static const mintDeep = Color(0xFF0B7A6B);
}

/// Esquemas de color Material 3 en claro y oscuro.
abstract final class AppColorSchemes {
  static const light = ColorScheme(
    brightness: Brightness.light,
    primary: BrandColors.cobalt,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE3E7FB),
    onPrimaryContainer: Color(0xFF1A2A8C),
    secondary: BrandColors.mintDeep,
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFD2F3EE),
    onSecondaryContainer: Color(0xFF064E45),
    // El coral es para avisos y acentos: con texto en tinta, nunca en blanco (2.6:1).
    tertiary: BrandColors.coral,
    onTertiary: BrandColors.ink,
    tertiaryContainer: Color(0xFFFFE3DA),
    onTertiaryContainer: Color(0xFF7A2A14),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF690005),
    surface: BrandColors.background,
    onSurface: BrandColors.ink,
    onSurfaceVariant: Color(0xFF4A5070),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFEEF0F7),
    surfaceContainerHigh: Color(0xFFE8EAF3),
    surfaceContainerHighest: Color(0xFFE1E4EF),
    outline: Color(0xFF7A7F99),
    outlineVariant: Color(0xFFD5D8E6),
    inverseSurface: Color(0xFF272C4A),
    onInverseSurface: Color(0xFFEFF0F8),
    inversePrimary: Color(0xFFA9B6FF),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
  );

  static const dark = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFA9B6FF),
    onPrimary: Color(0xFF0E1A66),
    primaryContainer: Color(0xFF24338F),
    onPrimaryContainer: Color(0xFFDDE1FF),
    secondary: Color(0xFF5ED8C4),
    onSecondary: Color(0xFF00382F),
    secondaryContainer: Color(0xFF0B5148),
    onSecondaryContainer: Color(0xFFC8F5EC),
    tertiary: Color(0xFFFFB59E),
    onTertiary: Color(0xFF3D1000),
    tertiaryContainer: Color(0xFF7A2A14),
    onTertiaryContainer: Color(0xFFFFDBD0),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Color(0xFF0E1230),
    onSurface: Color(0xFFE6E8F5),
    onSurfaceVariant: Color(0xFFB7BCD8),
    surfaceContainerLowest: Color(0xFF0A0D26),
    surfaceContainerLow: Color(0xFF131838),
    surfaceContainer: Color(0xFF161B3D),
    surfaceContainerHigh: Color(0xFF1E2449),
    surfaceContainerHighest: Color(0xFF272D55),
    outline: Color(0xFF8A8FAD),
    outlineVariant: Color(0xFF3A4066),
    inverseSurface: Color(0xFFE6E8F5),
    onInverseSurface: Color(0xFF1B2040),
    inversePrimary: BrandColors.cobalt,
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
  );
}

/// Colores de las personas del núcleo (avatares), como en el prototipo aprobado: cobalto,
/// menta, coral, violeta y pizarra. Cada color trae su texto: blanco sobre los oscuros y tinta
/// sobre menta y coral, porque el blanco no alcanza el contraste AA sobre ellos.
abstract final class PersonColors {
  static const List<({Color background, Color foreground})> palette = [
    (background: BrandColors.cobalt, foreground: Color(0xFFFFFFFF)),
    (background: BrandColors.mint, foreground: BrandColors.ink),
    (background: BrandColors.coral, foreground: BrandColors.ink),
    (background: Color(0xFF7A5AF8), foreground: Color(0xFFFFFFFF)),
    (background: Color(0xFF5A607E), foreground: Color(0xFFFFFFFF)),
  ];

  /// Color por posición en el núcleo: las cinco primeras personas nunca repiten color.
  static ({Color background, Color foreground}) forIndex(int index) => palette[index.abs() % palette.length];

  /// Color estable a partir del id de la persona, para pantallas que no conocen la posición.
  static ({Color background, Color foreground}) forId(String id) {
    var hash = 0;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return forIndex(hash);
  }
}

/// Un color de estado con su texto y su versión suave (contenedor).
@immutable
class StatusTone {
  const StatusTone({
    required this.color,
    required this.onColor,
    required this.container,
    required this.onContainer,
  });

  final Color color;
  final Color onColor;
  final Color container;
  final Color onContainer;

  static StatusTone lerp(StatusTone a, StatusTone b, double t) => StatusTone(
    color: Color.lerp(a.color, b.color, t)!,
    onColor: Color.lerp(a.onColor, b.onColor, t)!,
    container: Color.lerp(a.container, b.container, t)!,
    onContainer: Color.lerp(a.onContainer, b.onContainer, t)!,
  );
}

/// Colores semánticos de estado: éxito, alerta, error e información.
///
/// Se leen con `AppStatusColors.of(context).success`, etc.
@immutable
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  const AppStatusColors({
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
  });

  final StatusTone success;
  final StatusTone warning;
  final StatusTone error;
  final StatusTone info;

  static const light = AppStatusColors(
    success: StatusTone(
      color: Color(0xFF1E7D3A),
      onColor: Color(0xFFFFFFFF),
      container: Color(0xFFD5F1DC),
      onContainer: Color(0xFF0B4D1F),
    ),
    warning: StatusTone(
      color: Color(0xFF8A5300),
      onColor: Color(0xFFFFFFFF),
      container: Color(0xFFFFE7C2),
      onContainer: Color(0xFF5B2000),
    ),
    error: StatusTone(
      color: Color(0xFFB3261E),
      onColor: Color(0xFFFFFFFF),
      container: Color(0xFFFFDAD6),
      onContainer: Color(0xFF690005),
    ),
    info: StatusTone(
      color: Color(0xFF1F5FAF),
      onColor: Color(0xFFFFFFFF),
      container: Color(0xFFDCE8FA),
      onContainer: Color(0xFF0D3366),
    ),
  );

  static const dark = AppStatusColors(
    success: StatusTone(
      color: Color(0xFF8FD8A0),
      onColor: Color(0xFF003914),
      container: Color(0xFF1E5631),
      onContainer: Color(0xFFD5F1DC),
    ),
    warning: StatusTone(
      color: Color(0xFFFFC870),
      onColor: Color(0xFF452B00),
      container: Color(0xFF6B4100),
      onContainer: Color(0xFFFFE7C2),
    ),
    error: StatusTone(
      color: Color(0xFFFFB4AB),
      onColor: Color(0xFF690005),
      container: Color(0xFF93000A),
      onContainer: Color(0xFFFFDAD6),
    ),
    info: StatusTone(
      color: Color(0xFFA8C8FF),
      onColor: Color(0xFF00315F),
      container: Color(0xFF1F4A85),
      onContainer: Color(0xFFDCE8FA),
    ),
  );

  static AppStatusColors of(BuildContext context) =>
      Theme.of(context).extension<AppStatusColors>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  AppStatusColors copyWith({StatusTone? success, StatusTone? warning, StatusTone? error, StatusTone? info}) =>
      AppStatusColors(
        success: success ?? this.success,
        warning: warning ?? this.warning,
        error: error ?? this.error,
        info: info ?? this.info,
      );

  @override
  AppStatusColors lerp(ThemeExtension<AppStatusColors>? other, double t) {
    if (other is! AppStatusColors) return this;
    return AppStatusColors(
      success: StatusTone.lerp(success, other.success, t),
      warning: StatusTone.lerp(warning, other.warning, t),
      error: StatusTone.lerp(error, other.error, t),
      info: StatusTone.lerp(info, other.info, t),
    );
  }
}

/// Espaciado en múltiplos de 4 dp.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Margen lateral estándar de una pantalla.
  static const double screen = lg;
}

/// Radios de esquina.
abstract final class AppRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double full = 999;
}

/// Elevaciones (Material 3 usa sobre todo color de superficie, no sombras).
abstract final class AppElevation {
  static const double level0 = 0;
  static const double level1 = 1;
  static const double level2 = 3;
  static const double level3 = 6;
}

/// Medidas de accesibilidad.
abstract final class AppSizes {
  /// Objetivo táctil mínimo (Material y WCAG 2.5.8).
  static const double minTouchTarget = 48;
}

/// Familia tipográfica empaquetada en `assets/fonts/`.
const String appFontFamily = 'PlusJakartaSans';
