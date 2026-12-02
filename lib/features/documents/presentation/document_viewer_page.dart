import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';

import '../../ai/data/ai_repository.dart';
import '../../ai/presentation/ai_providers.dart';
import '../domain/document_catalog.dart';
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

  bool _extracting = false;
  bool _readingAi = false;

  /// Envía el texto del documento a la IA (Fase 3.2). Lo propuesto queda para revisión.
  Future<void> _readWithAi(MedicalDocument d) async {
    final sensitive = d.categoryInfo.sensitivity == Sensitivity.high;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leer con IA'),
        content: Text(sensitive
            ? 'Este documento es SENSIBLE (${d.categoryInfo.label}). Normalmente no se envía a la IA. '
                '¿Quieres enviar su texto, sin datos de identificación, de todas formas?'
            : 'Se enviará el texto de este documento, sin nombres ni datos de identificación, para '
                'proponer resultados, diagnósticos, medicamentos, alergias y vacunas. Tú revisarás todo antes de guardarlo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(sensitive ? 'Enviar igualmente' : 'Leer')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _readingAi = true);
    try {
      final n = await ref.read(aiRepositoryProvider)
          .extract(personId: widget.personId, documentId: d.id, allowSensitive: sensitive);
      messenger.showSnackBar(SnackBar(
        content: Text(n == 0
            ? 'La IA no encontró datos para proponer en este documento.'
            : 'La IA propuso $n dato(s). Quedan "sin verificar" hasta que los revises.'),
      ));
    } on AiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _readingAi = false);
    }
  }

  /// Muestra el texto extraído o, si aún no existe, lo extrae (OCR en el teléfono o PDF en el servidor).
  Future<void> _text(MedicalDocument d) async {
    final repo = ref.read(documentRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (!d.hasText) {
        final file = d.files.first;
        setState(() => _extracting = true);
        final bytes = await (_bytes ?? repo.download(file));
        await repo.extractText(
          personId: widget.personId,
          documentId: d.id,
          file: PickedFile(
            bytes: bytes,
            mimeType: file.mimeType,
            extension: file.isPdf ? 'pdf' : (file.mimeType == 'image/png' ? 'png' : 'jpg'),
          ),
        );
        messenger.showSnackBar(const SnackBar(content: Text('Texto extraído. Ya puedes buscar por su contenido.')));
        return;
      }
      final text = await repo.readText(d.textPath!);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (_, scroll) => ListView(
            controller: scroll,
            padding: const EdgeInsets.all(20),
            children: [
              Text('Texto del documento', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 4),
              const Text('Leído automáticamente; puede tener errores.', style: TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              SelectableText(text.isEmpty ? '(No se encontró texto)' : text),
            ],
          ),
        ),
      );
    } on DocumentException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _extracting = false);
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
          IconButton(
            tooltip: d.hasText ? 'Ver texto del documento' : 'Extraer texto',
            icon: _extracting
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(d.hasText ? Icons.article_outlined : Icons.document_scanner_outlined),
            onPressed: _extracting ? null : () => _text(d),
          ),
          if (d.hasText && (ref.watch(aiEnabledProvider).value ?? false))
            IconButton(
              tooltip: 'Leer con IA',
              icon: _readingAi
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_awesome_outlined),
              onPressed: _readingAi ? null : () => _readWithAi(d),
            ),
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
