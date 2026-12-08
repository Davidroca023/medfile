import 'package:material_ui/material_ui.dart';

import '../domain/clinical_record.dart';
import '../../../core/design/design.dart';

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
        return AppTextField(
          label: f.label,
          required: f.required,
          controller: controller,
          hint: f.hint,
          maxLines: f.kind == FieldKind.longText ? 3 : 1,
          maxLength: f.kind == FieldKind.longText ? 1000 : 120,
        );
      case FieldKind.date:
        final d = value as DateTime?;
        return AppDateField(
          label: f.label,
          value: d,
          required: f.required,
          onPick: () async {
            final picked = await showAppDatePicker(context, initialDate: d, yearsAhead: 5, helpText: f.label);
            if (picked != null) onChanged(picked);
          },
          onClear: () => onChanged(null),
        );
      case FieldKind.choice:
        return DropdownButtonFormField<String>(
          initialValue: value as String?,
          decoration: InputDecoration(labelText: label),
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
