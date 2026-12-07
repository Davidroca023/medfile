import 'package:material_ui/material_ui.dart';

/// Diálogo de confirmación sí/no común de la app (Fase 2.3). Devuelve true solo si se confirma;
/// cerrar el diálogo tocando fuera o con "atrás" cuenta como cancelar.
///
/// [destructive] marca acciones que borran o quitan algo: el botón sale en rojo de error
/// (Fase 3.2) y el lector de pantalla lo anuncia.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => ConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return ok == true;
}

class ConfirmDialog extends StatelessWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Cancelar',
    this.destructive = false,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      semanticLabel: title,
      title: Text(title),
      content: message == null ? null : SingleChildScrollView(child: Text(message!)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(cancelLabel)),
        // Un solo nodo: el lector de pantalla lee el botón y el aviso juntos.
        MergeSemantics(
          child: Semantics(
            hint: destructive ? 'Esta acción borra o quita algo' : null,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: destructive
                  ? FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError)
                  : null,
              child: Text(confirmLabel),
            ),
          ),
        ),
      ],
    );
  }
}
