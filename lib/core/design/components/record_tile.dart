import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../tokens.dart';

/// Fila de lista común para registros clínicos, síntomas y documentos (Fase 2.4).
/// Conserva el aspecto de ListTile; la línea secundaria se arma como "estado · parte · parte".
class RecordTile extends StatelessWidget {
  const RecordTile({
    super.key,
    required this.title,
    this.icon,
    this.leading,
    this.subtitleParts = const [],
    this.statusLabel,
    this.sensitive = false,
    this.hasAttachment = false,
    this.trailing,
    this.onTap,
  });

  final String title;

  /// Icono a la izquierda; [leading] lo reemplaza (p. ej. botón para escuchar la nota de voz).
  final IconData? icon;
  final Widget? leading;

  /// Partes de la línea secundaria, en orden. Las vacías se omiten.
  final List<String> subtitleParts;

  /// Severidad o estado (p. ej. "Grave", "Activo"); va primero en la línea secundaria.
  final String? statusLabel;

  /// Documento de sensibilidad alta (salud mental, genética…): muestra un candado.
  final bool sensitive;

  /// Tiene un documento de soporte adjunto.
  final bool hasAttachment;
  final Widget? trailing;
  final VoidCallback? onTap;

  String get subtitle => [?statusLabel, ...subtitleParts].where((p) => p.trim().isNotEmpty).join(' · ');

  @override
  Widget build(BuildContext context) {
    final extras = <Widget>[
      if (sensitive) const Icon(Symbols.lock_outline, size: 18, semanticLabel: 'Documento sensible'),
      if (hasAttachment) const Icon(Symbols.attach_file, size: 18, semanticLabel: 'Con documento de soporte'),
      ?trailing,
    ];
    return ListTile(
      leading: leading ?? (icon == null ? null : Icon(icon)),
      title: Text(title),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing: switch (extras.length) {
        0 => null,
        1 => extras.single,
        _ => Row(mainAxisSize: MainAxisSize.min, spacing: AppSpacing.xs, children: extras),
      },
      onTap: onTap,
    );
  }
}
