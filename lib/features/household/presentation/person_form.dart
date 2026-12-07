import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../domain/household.dart';
import '../../../core/design/components/app_date_picker.dart';

/// Campos comunes para crear una Persona: nombre, fecha de nacimiento y sexo al nacer.
class PersonFormFields extends StatefulWidget {
  const PersonFormFields({super.key, required this.nameLabel, required this.onChanged});

  final String nameLabel;
  final ValueChanged<PersonInput?> onChanged;

  @override
  State<PersonFormFields> createState() => _PersonFormFieldsState();
}

class _PersonFormFieldsState extends State<PersonFormFields> {
  final _name = TextEditingController();
  DateTime? _birthDate;
  SexAtBirth? _sex;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _notify() {
    final name = _name.text.trim();
    widget.onChanged(name.isEmpty || _birthDate == null || _sex == null
        ? null
        : PersonInput(fullName: name, birthDate: _birthDate!, sexAtBirth: _sex!));
  }

  Future<void> _pickDate() async {
    final picked = await showAppDatePicker(
      context,
      initialDate: _birthDate ?? DateTime(DateTime.now().year - 10),
      helpText: 'Fecha de nacimiento',
    );
    if (picked != null) {
      setState(() => _birthDate = picked);
      _notify();
    }
  }

  @override
  Widget build(BuildContext context) {
    final date = _birthDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          decoration: InputDecoration(labelText: widget.nameLabel, border: const OutlineInputBorder()),
          textCapitalization: TextCapitalization.words,
          maxLength: 100,
          onChanged: (_) => _notify(),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Symbols.cake),
          label: Text(date == null
              ? 'Fecha de nacimiento'
              : 'Nació el ${date.day}/${date.month}/${date.year}'),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<SexAtBirth>(
          initialValue: _sex,
          decoration: const InputDecoration(labelText: 'Sexo al nacer', border: OutlineInputBorder()),
          items: [
            for (final s in SexAtBirth.values) DropdownMenuItem(value: s, child: Text(s.label)),
          ],
          onChanged: (v) {
            setState(() => _sex = v);
            _notify();
          },
        ),
      ],
    );
  }
}
