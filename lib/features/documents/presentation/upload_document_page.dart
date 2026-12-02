import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/presentation/auth_providers.dart';
import '../domain/document_catalog.dart';
import '../domain/medical_document.dart';
import 'documents_providers.dart';
import 'file_source.dart';

/// Elige el archivo (cámara, galería o PDF) y completa título, fecha, categoría e institución.
class UploadDocumentPage extends ConsumerStatefulWidget {
  const UploadDocumentPage({super.key, required this.personId, required this.source});

  final String personId;
  final FileSource source;

  @override
  ConsumerState<UploadDocumentPage> createState() => _UploadDocumentPageState();
}

class _UploadDocumentPageState extends ConsumerState<UploadDocumentPage> {
  final _title = TextEditingController();
  final _institution = TextEditingController();
  PickedFile? _file;
  DateTime? _examDate;
  String? _category;
  String? _subtype;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
  }

  @override
  void dispose() {
    _title.dispose();
    _institution.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final f = await ref.read(appLockProvider.notifier)
          .withoutAutoLock(() => pickDocumentFile(widget.source));
      if (!mounted) return;
      if (f == null && _file == null) {
        context.pop(); // canceló sin elegir nada
        return;
      }
      if (f != null) setState(() => _file = f);
    } on DocumentException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 110),
      lastDate: now,
      initialDate: _examDate ?? now,
      helpText: 'Fecha del examen o documento',
    );
    if (d != null) setState(() => _examDate = d);
  }

  bool get _valid =>
      _file != null && _title.text.trim().isNotEmpty && _examDate != null && _category != null;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(documentRepositoryProvider);
      final file = _file!;
      final docId = await repo.upload(
        personId: widget.personId,
        file: file,
        data: NewDocument(
          title: _title.text,
          category: _category!,
          subtype: _subtype,
          examDate: _examDate!,
          institution: _institution.text,
        ),
      );
      // Texto para buscar por contenido (Fase 3.1), en segundo plano: si falla,
      // el documento ya quedó guardado y se puede reintentar desde el visor.
      unawaited(repo
          .extractText(personId: widget.personId, documentId: docId, file: file)
          .catchError((Object _) {}));
      if (mounted) context.pop();
    } on DocumentException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    final category = _category == null ? null : categoryById(_category!);
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo documento')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (file != null)
              SizedBox(
                height: 180,
                child: file.mimeType == 'application/pdf'
                    ? const Center(child: Icon(Icons.picture_as_pdf, size: 96))
                    : Image.memory(file.bytes, fit: BoxFit.contain),
              )
            else
              const SizedBox(height: 180, child: Center(child: CircularProgressIndicator())),
            const SizedBox(height: 8),
            TextButton(onPressed: _busy ? null : _pick, child: const Text('Cambiar archivo')),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Título', border: OutlineInputBorder()),
              maxLength: 120,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event),
              label: Text(_examDate == null
                  ? 'Fecha del examen'
                  : 'Fecha: ${_examDate!.day}/${_examDate!.month}/${_examDate!.year}'),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoría', border: OutlineInputBorder()),
              items: [
                for (final c in documentCatalog)
                  DropdownMenuItem(
                    value: c.id,
                    child: Text(c.sensitivity == Sensitivity.high ? '${c.label} (sensible)' : c.label),
                  ),
              ],
              onChanged: (v) => setState(() {
                _category = v;
                _subtype = null;
              }),
            ),
            if (category != null && category.subtypes.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey(category.id),
                initialValue: _subtype,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tipo (opcional)', border: OutlineInputBorder()),
                items: [for (final s in category.subtypes) DropdownMenuItem(value: s, child: Text(s))],
                onChanged: (v) => setState(() => _subtype = v),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _institution,
              decoration: const InputDecoration(
                labelText: 'Institución (opcional)',
                border: OutlineInputBorder(),
              ),
              maxLength: 120,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _valid && !_busy ? _save : null,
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
