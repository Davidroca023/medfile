import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Hoja inferior común (Fase 3.2): asa para arrastrar, título, contenido desplazable y margen
/// para el teclado y la barra del sistema. Devuelve lo que la hoja pase a `Navigator.pop`.
Future<T?> showAppBottomSheet<T>(BuildContext context, {String? title, required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => AppBottomSheet(title: title, child: builder(ctx)),
  );
}

/// Contenido de una hoja inferior; se usa a través de [showAppBottomSheet].
class AppBottomSheet extends StatelessWidget {
  const AppBottomSheet({super.key, this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Semantics(
      scopesRoute: true,
      namesRoute: title != null,
      label: title,
      explicitChildNodes: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Semantics(header: true, child: Text(title!, style: Theme.of(context).textTheme.titleLarge)),
                const SizedBox(height: AppSpacing.lg),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}
