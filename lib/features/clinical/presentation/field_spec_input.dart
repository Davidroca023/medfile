import 'package:material_ui/material_ui.dart';

import '../domain/clinical_record.dart';

/// Un campo de formulario descrito por un [FieldSpec]. Lo usan el formulario de registros
/// clínicos y el de resultados de laboratorio (Fase 2.2), para que todos se vean y se comporten igual.
class FieldSpecInput extends StatelessWidget {
  const FieldSpecInput({super.key, required this.spec, this.controller, this.value, required this.onChanged});

  final FieldSpec spec;

  /// Para [FieldKind.text] y [FieldKind.longText].
  final TextEditingController? controller;

  /// Para fecha (DateTime), opción (String) o interruptor (bool).
  final Object? value;
  final ValueChanged<Object?> onChanged;

  @override
  Widget build(BuildContext context) {
    final f = spec;
    final label = f.required ? '${f.label} *' : f.label;
    switch (f.kind) {
      case FieldKind.text:
      case FieldKind.longText:
        return TextField(
          controller: controller,
          maxLines: f.kind == FieldKind.longText ? 3 : 1,
          maxLength: f.kind == FieldKind.longText ? 1000 : 120,
          decoration: InputDecoration(labelText: label, hintText: f.hint, border: const OutlineInputBorder()),
        );
      case FieldKind.date:
        final d = value as DateTime?;
        return Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text(d == null ? label : '${f.label}: ${d.day}/${d.month}/${d.year}'),
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  firstDate: DateTime(now.year - 110),
                  lastDate: DateTime(now.year + 5),
                  initialDate: d ?? now,
                  helpText: f.label,
                );
                if (picked != null) onChanged(picked);
              },
            ),
          ),
          if (d != null)
            IconButton(
              tooltip: 'Quitar fecha',
              icon: const Icon(Icons.clear),
              onPressed: () => onChanged(null),
            ),
        ]);
      case FieldKind.choice:
        return DropdownButtonFormField<String>(
          initialValue: value as String?,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          items: [for (final c in f.choices.entries) DropdownMenuItem(value: c.key, child: Text(c.value))],
          onChanged: onChanged,
        );
      case FieldKind.toggle:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label),
          value: value == true,
          onChanged: onChanged,
        );
    }
  }
}
