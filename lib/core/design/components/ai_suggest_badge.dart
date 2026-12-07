import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../tokens.dart';

/// Insignia "IA sugiere" (Fase 3.2): marca un dato propuesto por la IA que la persona todavía
/// no ha confirmado. Siempre lleva texto; el lector de pantalla dice "sugerencia de IA, sin
/// confirmar".
class AiSuggestBadge extends StatelessWidget {
  const AiSuggestBadge({super.key, this.label = 'IA sugiere'});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Sugerencia de IA, sin confirmar',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(AppRadii.full),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.auto_awesome, size: 14, color: scheme.onSecondaryContainer),
              const SizedBox(width: AppSpacing.xs),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
