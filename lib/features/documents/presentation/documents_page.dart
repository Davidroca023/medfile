import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/design/design.dart';

import '../../household/presentation/household_providers.dart';
import '../domain/document_catalog.dart';
import '../domain/medical_document.dart';
import 'documents_providers.dart';
import 'file_source.dart';

/// Documentos de una persona: búsqueda, filtro por categoría y papelera (paso 1.4).
class DocumentsPage extends ConsumerStatefulWidget {
  const DocumentsPage({super.key, required this.personId, this.initialTrash = false});

  final String personId;

  /// Abre directamente la papelera (desde Documentos de la familia, Fase 4.4).
  final bool initialTrash;

  @override
  ConsumerState<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends ConsumerState<DocumentsPage> {
  String _query = '';
  String? _category;
  late bool _trash = widget.initialTrash;

  void _add() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (source, icon, label) in [
              (FileSource.camera, Symbols.photo_camera, 'Tomar foto'),
              (FileSource.gallery, Symbols.photo_library, 'Elegir de la galería'),
              (FileSource.pdf, Symbols.picture_as_pdf, 'Elegir un PDF'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/persona/${widget.personId}/documentos/nuevo?fuente=${source.name}');
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _restore(MedicalDocument d) async {
    try {
      await ref.read(documentRepositoryProvider).restore(personId: widget.personId, documentId: d.id);
    } on DocumentException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final person = ref.watch(personProvider(widget.personId)).value;
    final docs = ref.watch(documentsProvider(widget.personId));

    return Scaffold(
      appBar: AppBar(
        title: Text(_trash ? 'Papelera' : 'Documentos de ${person?.fullName ?? ''}'),
        actions: [
          IconButton(
            tooltip: _trash ? 'Ver documentos' : 'Ver papelera',
            icon: Icon(_trash ? Symbols.folder_open : Symbols.delete_outline),
            onPressed: () => setState(() => _trash = !_trash),
          ),
        ],
      ),
      floatingActionButton: _trash
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Symbols.add),
              label: const Text('Agregar'),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: AppTextField(
              label: 'Buscar',
              hint: 'Título, tipo o institución',
              prefixIcon: Symbols.search,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpacing.xs),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: const Text('Todas'),
                    selected: _category == null,
                    onSelected: (_) => setState(() => _category = null),
                  ),
                ),
                for (final c in documentCatalog)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(c.label),
                      selected: _category == c.id,
                      onSelected: (s) => setState(() => _category = s ? c.id : null),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: AsyncView(
              value: docs,
              errorMessage: 'No se pudieron cargar los documentos.',
              onRetry: () => ref.invalidate(documentsProvider(widget.personId)),
              data: (all) {
                final list = filterDocuments(all, category: _category, query: _query, trash: _trash);
                if (list.isEmpty) {
                  return EmptyState(
                    icon: _trash ? Symbols.delete_outline : Symbols.folder_open,
                    title: _trash
                        ? 'La papelera está vacía'
                        : all.isEmpty
                        ? 'Aún no hay documentos'
                        : 'Ningún documento coincide con la búsqueda',
                    message: !_trash && all.isEmpty ? 'Usa "Agregar" para subir el primero.' : null,
                  );
                }
                return PagedListView(
                  key: ValueKey((_category, _query, _trash)),
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final d = list[i];
                    final pdf = d.files.isNotEmpty && d.files.first.isPdf;
                    return RecordTile(
                      icon: switch (d.status) {
                        DocumentStatus.uploading => Symbols.cloud_upload,
                        DocumentStatus.error => Symbols.error_outline,
                        DocumentStatus.ready => pdf ? Symbols.picture_as_pdf : Symbols.image,
                      },
                      title: d.title,
                      subtitleParts: [
                        d.categoryInfo.label,
                        if (d.subtype != null) d.subtype!,
                        '${d.examDate.day}/${d.examDate.month}/${d.examDate.year}',
                        if (d.status == DocumentStatus.uploading) 'subiendo…',
                        if (d.status == DocumentStatus.error) 'error al subir',
                      ],
                      sensitive: d.categoryInfo.sensitivity == Sensitivity.high,
                      trailing: _trash
                          ? TextButton(onPressed: () => _restore(d), child: const Text('Restaurar'))
                          : null,
                      onTap: _trash || d.status != DocumentStatus.ready
                          ? null
                          : () => context.push('/persona/${widget.personId}/documentos/${d.id}'),
                    );
                  },
                );
              },
            ),
          ),
          if (_trash)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Los documentos de la papelera se eliminan definitivamente a los 30 días.'),
            ),
        ],
      ),
    );
  }
}
