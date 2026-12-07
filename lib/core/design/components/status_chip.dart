import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Tono de un [StatusChip].
enum StatusKind { success, warning, error, info, neutral }

/// Etiqueta corta de estado: "Activo", "Grave", "Vence pronto"… (Fase 3.2).
///
/// El color nunca va solo: siempre hay texto, y opcionalmente un icono, para quien no
/// distingue colores.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, this.kind = StatusKind.neutral, this.icon});

  final String label;
  final StatusKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = AppStatusColors.of(context);
    final (bg, fg) = switch (kind) {
      StatusKind.success => (status.success.container, status.success.onContainer),
      StatusKind.warning => (status.warning.container, status.warning.onContainer),
      StatusKind.error => (status.error.container, status.error.onContainer),
      StatusKind.info => (status.info.container, status.info.onContainer),
      StatusKind.neutral => (scheme.surfaceContainerHighest, scheme.onSurface),
    };
    return Semantics(
      label: 'Estado: $label',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.sm)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: AppSpacing.xs)],
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
