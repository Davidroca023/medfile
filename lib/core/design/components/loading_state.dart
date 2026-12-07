import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Indicador de carga centrado (Fase 3.2). Con [message] muestra el texto debajo
/// ("Leyendo el documento…"); el lector de pantalla siempre dice qué está pasando.
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Semantics(
        label: message ?? 'Cargando',
        liveRegion: true,
        excludeSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(message!, style: text.bodyMedium, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}
