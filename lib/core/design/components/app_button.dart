import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Variantes del botón MyHealth.
enum AppButtonVariant {
  /// Acción principal de la pantalla (relleno cobalto). Una por pantalla.
  primary,

  /// Acción secundaria (borde).
  secondary,

  /// Acción menor (solo texto).
  text,

  /// Borra o quita algo (relleno rojo de error).
  destructive,
}

/// Botón común (Fase 3.2). Alto mínimo de 48 dp, forma de píldora y estado "ocupado".
///
/// Con [busy] el botón muestra un indicador, se desactiva para no repetir la acción y el lector
/// de pantalla anuncia "procesando".
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.busy = false,
    this.expand = false,
    this.semanticsHint,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool busy;

  /// Ocupa todo el ancho disponible (formularios y hojas inferiores).
  final bool expand;

  /// Aviso adicional para el lector de pantalla (p. ej. qué se borra).
  final String? semanticsHint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onTap = busy ? null : onPressed;
    final indicatorColor = switch (variant) {
      AppButtonVariant.primary => scheme.onPrimary,
      AppButtonVariant.destructive => scheme.onError,
      _ => scheme.primary,
    };
    final Widget? leading = busy
        ? SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: indicatorColor),
          )
        : (icon == null ? null : Icon(icon, size: 20));
    final child = Text(label);

    final Widget button = switch (variant) {
      AppButtonVariant.primary =>
        leading == null
            ? FilledButton(onPressed: onTap, child: child)
            : FilledButton.icon(onPressed: onTap, icon: leading, label: child),
      AppButtonVariant.destructive =>
        leading == null
            ? FilledButton(onPressed: onTap, style: _destructive(scheme), child: child)
            : FilledButton.icon(onPressed: onTap, style: _destructive(scheme), icon: leading, label: child),
      AppButtonVariant.secondary =>
        leading == null
            ? OutlinedButton(onPressed: onTap, child: child)
            : OutlinedButton.icon(onPressed: onTap, icon: leading, label: child),
      AppButtonVariant.text =>
        leading == null
            ? TextButton(onPressed: onTap, child: child)
            : TextButton.icon(onPressed: onTap, icon: leading, label: child),
    };

    return MergeSemantics(
      child: Semantics(
        hint: busy ? 'Procesando' : semanticsHint,
        child: expand ? SizedBox(width: double.infinity, child: button) : button,
      ),
    );
  }

  static ButtonStyle _destructive(ColorScheme scheme) => FilledButton.styleFrom(
    backgroundColor: scheme.error,
    foregroundColor: scheme.onError,
    minimumSize: const Size(64, AppSizes.minTouchTarget),
  );
}
