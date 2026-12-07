import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../tokens.dart';

/// Error al cargar (Fase 3.2): mensaje en español y "Reintentar" si se da [onRetry].
/// El lector de pantalla lo anuncia en cuanto aparece.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry, this.showIcon = true});

  final String message;
  final VoidCallback? onRetry;

  /// Las pantallas antiguas solo mostraban el texto; la galería y las nuevas muestran el icono.
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showIcon) ...[
                ExcludeSemantics(child: Icon(Symbols.error_outline, size: 40, color: scheme.error)),
                const SizedBox(height: AppSpacing.md),
              ],
              Text(message, textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Symbols.refresh),
                  label: const Text('Reintentar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
