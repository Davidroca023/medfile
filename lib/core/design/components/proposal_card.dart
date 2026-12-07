import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../tokens.dart';
import 'ai_suggest_badge.dart';

/// Un dato propuesto en "Por revisar" (Fase 2.4), venga de la IA o de un archivo FHIR importado.
/// Las tres acciones van en la misma tarjeta: Confirmar, Corregir y Descartar.
/// No sabe guardar nada: cada acción la resuelve la pantalla con la lógica existente.
class ProposalCard extends StatelessWidget {
  const ProposalCard({
    super.key,
    required this.kindLabel,
    required this.imported,
    required this.title,
    this.summary = '',
    this.origin,
    required this.onConfirm,
    required this.onEdit,
    required this.onDiscard,
    this.busy = false,
  });

  /// Tipo de dato: "Resultado de laboratorio", "Alergia"…
  final String kindLabel;

  /// true: archivo FHIR importado; false: propuesto por IA.
  final bool imported;
  final String title;
  final String summary;

  /// De dónde salió: título del documento o nombre del archivo importado.
  final String? origin;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  final VoidCallback onDiscard;

  /// Mientras se guarda, las acciones se desactivan para no repetirlas.
  final bool busy;

  String get sourceLabel => imported ? 'importado' : 'propuesto por IA';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: '$kindLabel, $sourceLabel',
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.screen, vertical: AppSpacing.xs),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.sm, AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (imported) ...[
                    const Icon(Symbols.file_download, size: 16),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Flexible(child: Text('$kindLabel · $sourceLabel', style: text.labelMedium)),
                  if (!imported) ...[const SizedBox(width: AppSpacing.sm), const AiSuggestBadge()],
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(title, style: text.titleMedium),
              if (summary.isNotEmpty) Text(summary),
              if (origin != null && origin!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(imported ? 'Archivo: $origin' : 'De: $origin', style: text.bodySmall),
                ),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpacing.xs,
                  children: [
                    TextButton(
                      onPressed: busy ? null : onDiscard,
                      child: Text('Descartar', semanticsLabel: 'Descartar $title'),
                    ),
                    TextButton(
                      onPressed: busy ? null : onEdit,
                      child: Text('Corregir', semanticsLabel: 'Corregir $title antes de guardar'),
                    ),
                    FilledButton.tonal(
                      onPressed: busy ? null : onConfirm,
                      child: busy
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text('Confirmar', semanticsLabel: 'Confirmar $title'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
