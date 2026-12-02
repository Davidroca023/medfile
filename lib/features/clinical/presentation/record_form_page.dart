import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../documents/presentation/documents_providers.dart';
import '../domain/clinical_record.dart';
import 'clinical_providers.dart';

/// Formulario genérico para crear o editar un registro clínico.
class RecordFormPage extends ConsumerStatefulWidget {
  const RecordFormPage({super.key, required this.personId, required this.type, this.recordId});

  final String personId;
  final RecordType type;

  /// null = nuevo registro.
  final String? recordId;

  @override
  ConsumerState<RecordFormPage> createState() => _RecordFormPageState();
}

class _RecordFormPageState extends ConsumerState<RecordFormPage> {
  final Map<String, Object?> _values = {};
  final Map<String, TextEditingController> _text = {};
  String? _sourceDocId;
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final f in widget.type.fields) {
      if (f.kind == FieldKind.text || f.kind == FieldKind.longText) {
        _text[f.key] = TextEditingController();
      }
    }
    if (widget.recordId == null) {
      _loaded = true;
      if (widget.type == RecordType.medication) _values['active'] = true;
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(ClinicalRecord r) {
    _values.addAll(r.values);
    for (final e in _text.entries) {
      e.value.text = (r.values[e.key] as String?) ?? '';
    }
    _sourceDocId = r.sourceDocId;
    _loaded = true;
  }

  Map<String, Object?> get _collected => {
        ..._values,
        for (final e in _text.entries) e.key: e.value.text,
      };

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(clinicalRepositoryProvider).save(widget.personId, widget.type, _collected,
          id: widget.recordId, sourceDocId: _sourceDocId);
      if (mounted) context.pop();
    } on ClinicalException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Eliminar ${widget.type.singular.toLowerCase()}?'),
        content: const Text('Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(clinicalRepositoryProvider).delete(widget.personId, widget.type, widget.recordId!);
      if (mounted) context.pop();
    } on ClinicalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Widget _field(FieldSpec f) {
    final label = f.required ? '${f.label} *' : f.label;
    switch (f.kind) {
      case FieldKind.text:
      case FieldKind.longText:
        return TextField(
          controller: _text[f.key],
          maxLines: f.kind == FieldKind.longText ? 3 : 1,
          maxLength: f.kind == FieldKind.longText ? 1000 : 120,
          decoration: InputDecoration(labelText: label, hintText: f.hint, border: const OutlineInputBorder()),
        );
      case FieldKind.date:
        final d = _values[f.key] as DateTime?;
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
                if (picked != null) setState(() => _values[f.key] = picked);
              },
            ),
          ),
          if (d != null)
            IconButton(
              tooltip: 'Quitar fecha',
              icon: const Icon(Icons.clear),
              onPressed: () => setState(() => _values[f.key] = null),
            ),
        ]);
      case FieldKind.choice:
        return DropdownButtonFormField<String>(
          initialValue: _values[f.key] as String?,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          items: [for (final c in f.choices.entries) DropdownMenuItem(value: c.key, child: Text(c.value))],
          onChanged: (v) => setState(() => _values[f.key] = v),
        );
      case FieldKind.toggle:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label),
          value: _values[f.key] == true,
          onChanged: (v) => setState(() => _values[f.key] = v),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      final records = ref.watch(clinicalRecordsProvider((widget.personId, widget.type))).value;
      final r = records?.where((x) => x.id == widget.recordId).firstOrNull;
      if (r != null) {
        _fill(r);
      } else {
        return Scaffold(
          appBar: AppBar(),
          body: Center(child: records == null ? const CircularProgressIndicator() : const Text('Registro no encontrado.')),
        );
      }
    }
    final docs = ref.watch(documentsProvider(widget.personId)).value
            ?.where((d) => !d.isDeleted)
            .toList() ??
        const [];
    final editing = widget.recordId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? widget.type.singular : 'Agregar ${widget.type.singular.toLowerCase()}'),
        actions: [
          if (editing)
            IconButton(tooltip: 'Eliminar', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            for (final f in widget.type.fields) ...[_field(f), const SizedBox(height: 12)],
            DropdownButtonFormField<String?>(
              initialValue: docs.any((d) => d.id == _sourceDocId) ? _sourceDocId : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Documento de soporte (opcional)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Ninguno')),
                for (final d in docs) DropdownMenuItem<String?>(value: d.id, child: Text(d.title)),
              ],
              onChanged: (v) => setState(() => _sourceDocId = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 24),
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
