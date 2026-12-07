import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'person_avatar.dart';
import 'status_chip.dart';

/// Tarjeta de una persona del núcleo (Fase 3.2): iniciales, nombre, una línea de contexto
/// ("12 años · Hija") y etiquetas opcionales ("Menor", "Invitación pendiente").
class PersonCard extends StatelessWidget {
  const PersonCard({
    super.key,
    required this.name,
    this.subtitle,
    this.colorIndex = 0,
    this.tags = const [],
    this.selected = false,
    this.trailing,
    this.onTap,
  });

  final String name;
  final String? subtitle;

  /// Posición de la persona en el núcleo: define el color de su avatar ([PersonColors]).
  final int colorIndex;
  final List<StatusChip> tags;

  /// Persona elegida en un selector: borde cobalto y anunciado como "seleccionada".
  final bool selected;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Iniciales para el avatar; ver [PersonAvatar.initialsOf].
  static String initialsOf(String name) => PersonAvatar.initialsOf(name);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.lg),
      side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 2 : 1),
    );
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: [name, ?subtitle, ...tags.map((t) => t.label)].join(', '),
      excludeSemantics: trailing == null,
      child: Card(
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget + AppSpacing.lg),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  PersonAvatar(name: name, colorIndex: colorIndex, radius: 24),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: ExcludeSemantics(
                      excluding: trailing == null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                          if (subtitle != null)
                            Text(subtitle!, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                          if (tags.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: tags),
                          ],
                        ],
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
