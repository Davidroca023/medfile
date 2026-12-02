import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';

import '../domain/medical_document.dart';
import 'documents_providers.dart';

/// Visor dentro de la app (foto o PDF), con renombrar y enviar a la papelera.
/// El archivo se descarga a memoria; no se guarda en el teléfono.
class DocumentViewerPage extends ConsumerStatefulWidget {
  const DocumentViewerPage({super.key, required this.personId, required this.documentId});

  final String personId;
  final String documentId;

  @override
  ConsumerState<DocumentViewerPage> createState() => _DocumentViewerPageState();
}

class _DocumentViewerPageState extends ConsumerState<DocumentViewerPage> {
  Future<Uint8List>? _bytes;
  PdfControllerPinch? _pdf;
  String? _loadedPath;

  @override
  void dispose() {
    _pdf?.dispose();
    super.dispose();
  }

  void _load(DocumentFile file) {
    if (_loadedPath == file.storagePath) return;
    _loadedPath = file.storagePath;
    _bytes = ref.read(documentRepositoryProvider).download(file);
    if (file.isPdf) {
      _pdf = PdfControllerPinch(document: _bytes!.then(PdfDocument.openData));
    }
  }

  Future<void> _rename(MedicalDocument d) async {
    final controller = TextEditingController(text: d.title);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renombrar'),
        content: TextField(controller: controller, autofocus: true, maxLength: 120),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Guardar')),
        ],
      ),
    );
    controller.dispose();
    if (title == null) return;
    try {
      await ref.read(documentRepositoryProvider)
          .rename(personId: widget.personId, documentId: d.id, title: title);
    } on DocumentException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _trash(MedicalDocument d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Enviar a la papelera?'),
        content: const Text('Podrás restaurarlo durante 30 días. Después se elimina definitivamente.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enviar a la papelera')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(documentRepositoryProvider).moveToTrash(personId: widget.personId, documentId: d.id);
      if (mounted) context.pop();
    } on DocumentException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(documentsProvider(widget.personId)).value;
    final d = docs?.where((x) => x.id == widget.documentId).firstOrNull;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: docs == null ? const CircularProgressIndicator() : const Text('Documento no encontrado.')),
      );
    }
    final file = d.files.isEmpty ? null : d.files.first;
    if (file != null) _load(file);

    return Scaffold(
      appBar: AppBar(
        title: Text(d.title),
        actions: [
          IconButton(tooltip: 'Renombrar', icon: const Icon(Icons.edit_outlined), onPressed: () => _rename(d)),
          IconButton(tooltip: 'Enviar a la papelera', icon: const Icon(Icons.delete_outline), onPressed: () => _trash(d)),
        ],
      ),
      body: file == null
          ? const Center(child: Text('Este documento no tiene archivo.'))
          : file.isPdf
              ? PdfViewPinch(controller: _pdf!)
              : FutureBuilder<Uint8List>(
                  future: _bytes,
                  builder: (_, snap) {
                    if (snap.hasError) return const Center(child: Text('No se pudo abrir el archivo.'));
                    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                    return InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(snap.data!)));
                  },
                ),
    );
  }
}
