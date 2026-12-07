import 'package:material_ui/material_ui.dart';

/// Mensaje de error dentro de un formulario o una hoja ("No se pudo guardar…") (Fase 3.3).
/// Usa el color de error del tema y el lector de pantalla lo anuncia en cuanto aparece.
class InlineError extends StatelessWidget {
  const InlineError(this.message, {super.key, this.textAlign});

  final String message;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      textAlign: textAlign,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error),
    ),
  );
}
