import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'app_button.dart';

/// Lista larga que muestra [pageSize] elementos y un botón "Ver más" para los siguientes
/// (Fase 6.1, D34). Solo pagina en pantalla: los datos ya están en memoria, así que la búsqueda y
/// los resúmenes siguen viendo todo. Para volver a la primera página al cambiar un filtro, el
/// llamador le da una `key` que cambie con el filtro.
class PagedListView extends StatefulWidget {
  const PagedListView({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.leading = const [],
    this.padding,
    this.pageSize = defaultPageSize,
  });

  static const defaultPageSize = 50;

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Contenido fijo antes de la lista (gráfica, explicación); no cuenta para la página.
  final List<Widget> leading;
  final EdgeInsetsGeometry? padding;
  final int pageSize;

  @override
  State<PagedListView> createState() => _PagedListViewState();
}

class _PagedListViewState extends State<PagedListView> {
  late int _visible = widget.pageSize;

  @override
  Widget build(BuildContext context) {
    final shown = widget.itemCount < _visible ? widget.itemCount : _visible;
    final remaining = widget.itemCount - shown;
    final lead = widget.leading.length;
    return ListView.builder(
      padding: widget.padding,
      itemCount: lead + shown + (remaining > 0 ? 1 : 0),
      itemBuilder: (context, i) {
        if (i < lead) return widget.leading[i];
        final index = i - lead;
        if (index < shown) return widget.itemBuilder(context, index);
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: AppButton(
              label: 'Ver más (quedan $remaining)',
              variant: AppButtonVariant.secondary,
              onPressed: () => setState(() => _visible += widget.pageSize),
            ),
          ),
        );
      },
    );
  }
}
