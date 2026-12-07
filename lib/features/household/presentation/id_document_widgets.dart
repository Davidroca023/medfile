import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../domain/household.dart';
import 'household_providers.dart';

/// Pide tipo y número de documento. Devuelve el documento, o null si se cancela.
/// [clear] = true cuando la persona eligió quitarlo.
Future<({IdDocument? document, bool clear})?> askIdDocument(BuildContext context, {IdDocument? current}) {
  return showDialog<({IdDocument? document, bool clear})>(
    context: context,
    builder: (_) => _IdDocumentDialog(current: current),
  );
}

class _IdDocumentDialog extends StatefulWidget {
  const _IdDocumentDialog({this.current});
  final IdDocument? current;

  @override
  State<_IdDocumentDialog> createState() => _IdDocumentDialogState();
}

class _IdDocumentDialogState extends State<_IdDocumentDialog> {
  late IdType _type = widget.current?.type ?? IdType.CC;
  late final _number = TextEditingController(text: widget.current?.number ?? '');
  String? _error;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _save() {
    final err = IdDocument.validate(_number.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context, (document: IdDocument(type: _type, number: _number.text.trim()), clear: false));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Documento de identidad'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<IdType>(
          initialValue: _type,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Tipo', border: OutlineInputBorder()),
          items: [for (final t in IdType.values) DropdownMenuItem(value: t, child: Text(t.label))],
          onChanged: (v) => setState(() => _type = v ?? _type),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _number,
          decoration: InputDecoration(
            labelText: 'Número',
            helperText: 'Sin puntos ni espacios',
            errorText: _error,
            border: const OutlineInputBorder(),
          ),
          keyboardType: _type == IdType.PA ? TextInputType.text : TextInputType.number,
          maxLength: 20,
          onSubmitted: (_) => _save(),
        ),
        const Text('Se incluye al compartir la historia con el médico o su software, para identificar a la persona.'),
      ],
    ),
    actions: [
      if (widget.current != null)
        TextButton(onPressed: () => Navigator.pop(context, (document: null, clear: true)), child: const Text('Quitar')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: _save, child: const Text('Guardar')),
    ],
  );
}

/// Pide el documento y lo guarda en la ficha. Devuelve true si cambió.
Future<bool> editIdDocument(BuildContext context, WidgetRef ref, PersonSummary person) async {
  final r = await askIdDocument(context, current: person.idDocument);
  if (r == null) return false;
  try {
    await ref
        .read(householdRepositoryProvider)
        .setIdDocument(personId: person.personId, document: r.clear ? null : r.document);
    return true;
  } on FirebaseException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.code == 'permission-denied'
                ? 'No tienes permiso para cambiar los datos de esta persona.'
                : 'No se pudo guardar (${e.code}).',
          ),
        ),
      );
    }
    return false;
  }
}

/// Fila de la ficha con el documento de identidad.
class IdDocumentTile extends ConsumerWidget {
  const IdDocumentTile({super.key, required this.person});
  final PersonSummary person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = person.idDocument;
    final canEdit = person.canManage || person.isCaregiver;
    return ListTile(
      leading: const Icon(Symbols.badge),
      title: Text(d == null ? 'Documento de identidad' : d.type.label),
      subtitle: Text(
        d?.number ?? (canEdit ? 'Agrégalo para identificar a la persona ante el médico' : 'Sin registrar'),
      ),
      trailing: canEdit ? const Icon(Symbols.edit) : null,
      onTap: canEdit ? () => editIdDocument(context, ref, person) : null,
    );
  }
}
