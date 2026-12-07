import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/field_spec_input.dart';
import '../domain/lab.dart';
import 'lab_providers.dart';
import '../../../core/design/components/inline_error.dart';

/// Agregar a mano un resultado de laboratorio (Fase 2.2). Queda marcado como fuente manual.
class LabFormPage extends ConsumerStatefulWidget {
  const LabFormPage({super.key, required this.personId, this.name, this.unit});

  final String personId;

  /// Para agregar otro resultado del mismo examen (desde su gráfica).
  final String? name;
  final String? unit;

  @override
  ConsumerState<LabFormPage> createState() => _LabFormPageState();
}

class _LabFormPageState extends ConsumerState<LabFormPage> {
  final Map<String, Object?> _values = {};
  final Map<String, TextEditingController> _text = {};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final f in labFormFields) {
      if (f.kind == FieldKind.text || f.kind == FieldKind.longText) _text[f.key] = TextEditingController();
    }
    _text['name']!.text = widget.name ?? '';
    _text['unit']!.text = widget.unit ?? '';
    _values['date'] = DateTime.now();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final parsed = NewLabResult.fromForm({..._values, for (final e in _text.entries) e.key: e.value.text});
    if (parsed.error != null) {
      setState(() => _error = parsed.error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(labRepositoryProvider).addManual(widget.personId, parsed.result!);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo guardar el resultado. Revisa tu conexión y que tengas permiso para agregar datos a esta historia.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Agregar resultado')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text('Copia el resultado tal como aparece en el examen. Si el valor no es un número '
                '(por ejemplo "Negativo"), escríbelo igual.'),
            const SizedBox(height: 16),
            for (final f in labFormFields) ...[
              FieldSpecInput(
                spec: f,
                controller: _text[f.key],
                value: _values[f.key],
                onChanged: (v) => setState(() => _values[f.key] = v),
              ),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              InlineError(_error!),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Abre el formulario. Muestra un aviso al guardar.
Future<void> openLabForm(BuildContext context, String personId, {String? name, String? unit}) async {
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => LabFormPage(personId: personId, name: name, unit: unit)),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Resultado guardado.')));
  }
}
