import 'package:material_ui/material_ui.dart';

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

  int get _addSlot => destinations.length ~/ 2;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = <Widget>[
      for (final d in destinations)
        NavigationDestination(
          icon: _badged(d, d.icon),
          selectedIcon: _badged(d, d.selectedIcon ?? d.icon),
          label: d.label,
          tooltip: d.badgeCount > 0 ? '${d.label}, ${d.badgeCount} pendientes' : d.label,
        ),
    ];
    if (onAdd != null) {
      items.insert(
        _addSlot,
        NavigationDestination(
          icon: CircleAvatar(
            radius: 20,
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            child: const Icon(Icons.add),
          ),
          label: addLabel,
          tooltip: addLabel,
        ),
      );
    }
    final visibleSelected = onAdd != null && selectedIndex >= _addSlot ? selectedIndex + 1 : selectedIndex;
    return NavigationBar(
      selectedIndex: visibleSelected,
      onDestinationSelected: (i) {
        if (onAdd != null && i == _addSlot) {
          onAdd!();
        } else {
          onSelected(onAdd != null && i > _addSlot ? i - 1 : i);
        }
      },
      destinations: items,
    );
  }

  static Widget _badged(AppNavDestination d, IconData icon) => d.badgeCount > 0
      ? Badge(label: Text(d.badgeCount > 99 ? '99+' : '${d.badgeCount}'), child: Icon(icon))
      : Icon(icon);
}
