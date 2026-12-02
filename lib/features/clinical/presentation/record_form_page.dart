import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/data/ai_repository.dart';
import '../../ai/domain/ai_proposal.dart';
import '../../ai/presentation/ai_providers.dart';
import '../../ai/presentation/review_page.dart' show proposalsRepositoryProvider;
import '../../auth/presentation/auth_providers.dart';
import '../../documents/domain/medical_document.dart';
import '../../documents/presentation/documents_providers.dart';
import '../../documents/presentation/file_source.dart';
import '../domain/clinical_record.dart';
import 'clinical_providers.dart';

/// Formulario genérico para crear o editar un registro clínico.
class RecordFormPage extends ConsumerStatefulWidget {
  const RecordFormPage({
    super.key,
    required this.personId,
    required this.type,
    this.recordId,
    this.prefill,
    this.proposalId,
    this.sourceDocId,
  });

  final String personId;
  final RecordType type;

  /// null = nuevo registro.
  final String? recordId;

  /// Valores propuestos por la IA (Fase 3.3); el usuario los revisa antes de guardar.
  final Map<String, Object?>? prefill;
  final String? proposalId;
  final String? sourceDocId;

  @override
  ConsumerState<RecordFormPage> createState() => _RecordFormPageState();
}

class _RecordFormPageState extends ConsumerState<RecordFormPage> {
  final Map<String, Object?> _values = {};
  final Map<String, TextEditingController> _text = {};
  String? _sourceDocId;
  String? _proposalId;
  bool _fromAi = false;
  bool _photoBusy = false;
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
      if (widget.prefill != null) _applyPrefill(widget.prefill!, widget.proposalId, widget.sourceDocId);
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

  void _applyPrefill(Map<String, Object?> values, String? proposalId, String? sourceDocId) {
    _values.addAll(values);
    for (final e in _text.entries) {
      if (values[e.key] is String) e.value.text = values[e.key]! as String;
    }
    _proposalId = proposalId;
    _sourceDocId = sourceDocId ?? _sourceDocId;
    _fromAi = true;
  }

  /// Toma una foto del resultado, la guarda como documento, la lee (OCR + IA) y llena el formulario.
  Future<void> _fromPhoto() async {
    final pType = proposalTypeFor(widget.type);
    if (pType == null) return;
    final lock = ref.read(appLockProvider.notifier);
    final picked = await lock.withoutAutoLock(() => pickDocumentFile(FileSource.camera));
    if (picked == null || !mounted) return;
    setState(() {
      _photoBusy = true;
      _error = null;
    });
    try {
      final docs = ref.read(documentRepositoryProvider);
      final now = DateTime.now();
      final docId = await docs.upload(
        personId: widget.personId,
        file: picked,
        data: NewDocument(
          title: 'Foto: ${widget.type.singular.toLowerCase()} (${now.day}/${now.month}/${now.year})',
          category: switch (widget.type) {
            RecordType.medication => 'medicamentos',
            RecordType.immunization => 'vacunacion',
            _ => 'diagnosticos',
          },
          examDate: now,
        ),
      );
      await docs.extractText(personId: widget.personId, documentId: docId, file: picked);
      await ref.read(aiRepositoryProvider).extract(personId: widget.personId, documentId: docId);
      final pending = await ref.read(proposalsRepositoryProvider).watchPending(widget.personId).first;
      final match = pending.where((p) => p.documentId == docId && p.type == pType).firstOrNull;
      if (!mounted) return;
      setState(() {
        _sourceDocId = docId;
        if (match == null) {
          _error = 'La foto quedó guardada, pero la IA no encontró ${widget.type.singular.toLowerCase()} en ella. Llena los datos a mano.';
        } else {
          _applyPrefill(match.toFormValues(), match.id, docId);
        }
      });
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on DocumentException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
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
      final id = await ref.read(clinicalRepositoryProvider).save(widget.personId, widget.type, _collected,
          id: widget.recordId, sourceDocId: _sourceDocId);
      if (_proposalId != null) {
        await ref.read(proposalsRepositoryProvider).markAccepted(
            widget.personId, _proposalId!, 'persons/${widget.personId}/${widget.type.collection}/$id');
      }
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
            if (!editing && proposalTypeFor(widget.type) != null && (ref.watch(aiEnabledProvider).value ?? false)) ...[
              OutlinedButton.icon(
                onPressed: _photoBusy || _busy ? null : _fromPhoto,
                icon: _photoBusy
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.document_scanner_outlined),
                label: Text(_photoBusy ? 'Leyendo la foto…' : 'Llenar desde una foto del resultado'),
              ),
              const SizedBox(height: 12),
            ],
            if (_fromAi)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(children: [
                  Icon(Icons.auto_awesome_outlined),
                  SizedBox(width: 8),
                  Expanded(child: Text('Datos propuestos por IA. Compáralos con el documento y corrige lo necesario antes de guardar.')),
                ]),
              ),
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
