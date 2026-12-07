import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Avatar de una persona: sus iniciales sobre su color del núcleo ([PersonColors]).
/// Es decorativo para el lector de pantalla: el nombre ya se lee al lado.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.name, required this.colorIndex, this.radius = 20});

  final String name;

  /// Posición de la persona en el núcleo; ver [PersonColors.forIndex].
  final int colorIndex;
  final double radius;

  /// Iniciales: primera letra de las dos primeras palabras.
  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2);
    final letters = parts.map((p) => p.characters.first.toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }

  @override
  Widget build(BuildContext context) {
    final colors = PersonColors.forIndex(colorIndex);
    final style =
        (radius >= 24 ? Theme.of(context).textTheme.titleMedium : Theme.of(context).textTheme.labelLarge)
            ?.copyWith(color: colors.foreground, fontWeight: FontWeight.w700);
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: colors.background,
        foregroundColor: colors.foreground,
        child: MediaQuery.withNoTextScaling(child: Text(initialsOf(name), style: style)),
      ),
    );
  }
}
