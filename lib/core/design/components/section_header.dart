import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Título de una sección dentro de una pantalla, con una acción opcional a la derecha
/// ("Ver todo", "Agregar") (Fase 3.2). El lector de pantalla lo trata como encabezado.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction, this.padding});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding:
          padding ??
          const EdgeInsets.fromLTRB(AppSpacing.screen, AppSpacing.lg, AppSpacing.sm, AppSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(title, style: text.titleMedium)),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              child: Text(actionLabel!, semanticsLabel: '$actionLabel: $title'),
            ),
        ],
      ),
    );
  }
}
