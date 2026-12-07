import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../tokens.dart';

/// Un destino de la barra inferior.
class AppNavDestination {
  const AppNavDestination({required this.icon, required this.label, this.selectedIcon, this.badgeCount = 0});

  final IconData icon;
  final IconData? selectedIcon;
  final String label;

  /// Pendientes (p. ej. en "Por revisar"); 0 no muestra insignia.
  final int badgeCount;
}

/// Barra de navegación inferior MyHealth (Fase 3.2), con el botón central "+" opcional
/// del mapa de la Fase 1: Inicio | Salud | + | Documentos | Por revisar.
///
/// Sigue el prototipo aprobado: los destinos se reparten el ancho y el "+" ocupa una columna
/// fija de 60 dp, para que "Documentos" quepa en una línea en un teléfono de 360 dp.
/// El "+" no es un destino: al tocarlo se llama [onAdd] y la pestaña seleccionada no cambia.
/// [selectedIndex] y [onSelected] cuentan solo los destinos, sin el "+".
class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.onAdd,
    this.addLabel = 'Agregar',
  });

  final List<AppNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Si se da, se pone un "+" en el centro.
  final VoidCallback? onAdd;
  final String addLabel;

  static const double height = 72;
  static const double addSlotWidth = 60;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final addSlot = destinations.length ~/ 2;
    final items = <Widget>[
      for (var i = 0; i < destinations.length; i++)
        Expanded(
          child: _DestinationButton(
            destination: destinations[i],
            selected: i == selectedIndex,
            onTap: () => onSelected(i),
          ),
        ),
    ];
    if (onAdd != null) {
      items.insert(
        addSlot,
        SizedBox(
          width: addSlotWidth,
          child: Center(
            child: Tooltip(
              message: addLabel,
              child: Semantics(
                button: true,
                label: addLabel,
                excludeSemantics: true,
                child: Material(
                  color: scheme.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onAdd,
                    child: SizedBox.square(
                      dimension: AppSizes.minTouchTarget,
                      child: Icon(Symbols.add, color: scheme.onPrimary, size: 28),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: Border(top: BorderSide(color: scheme.outlineVariant)),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Row(children: items),
        ),
      ),
    );
  }
}

class _DestinationButton extends StatelessWidget {
  const _DestinationButton({required this.destination, required this.selected, required this.onTap});

  final AppNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final d = destination;
    final color = selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    // Material Symbols: el destino activo va relleno (fill 1), los demás en contorno.
    Widget icon = Icon(selected ? (d.selectedIcon ?? d.icon) : d.icon, color: color, fill: selected ? 1 : 0);
    if (d.badgeCount > 0) {
      icon = Badge(label: Text(d.badgeCount > 99 ? '99+' : '${d.badgeCount}'), child: icon);
    }
    final semanticLabel = d.badgeCount > 0 ? '${d.label}, ${d.badgeCount} pendientes' : d.label;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 56,
              height: 32,
              decoration: BoxDecoration(
                color: selected ? scheme.primaryContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadii.full),
              ),
              child: Center(child: icon),
            ),
            const SizedBox(height: AppSpacing.xs),
            // Como en la barra de Material: el texto crece hasta 1,3x para no romper la barra;
            // si aun así no cabe, se reduce en vez de partirse en dos líneas.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    d.label,
                    maxLines: 1,
                    style: (selected ? text.labelMedium : text.labelSmall)?.copyWith(
                      color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                      fontSize: text.labelSmall?.fontSize,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
