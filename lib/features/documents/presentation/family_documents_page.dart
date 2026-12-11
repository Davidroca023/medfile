import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import '../../shell/presentation/add_sheet.dart';
import '../../shell/presentation/family_providers.dart';
import '../domain/document_catalog.dart';
import '../domain/medical_document.dart';
import 'documents_providers.dart';

/// Documentos de toda la familia (Fase 4.4): una sola lista con filtro por persona, búsqueda y
/// categoría. Solo junta las listas por persona que esta cuenta ya puede leer.
class FamilyDocumentsPage extends ConsumerStatefulWidget {
  const FamilyDocumentsPage({super.key});

  @override
  ConsumerState<FamilyDocumentsPage> createState() => _FamilyDocumentsPageState();
}

class _FamilyDocumentsPageState extends ConsumerState<FamilyDocumentsPage> {
  String _query = '';
  String? _category;
  String? _personId;

  @override
  Widget build(BuildContext context) {
    final persons = ref.watch(readablePersonsProvider);
    // Si la persona elegida ya no es legible (p. ej. le quitaron el acceso), se vuelve a "Todos".
    final selected = persons.any((r) => r.person.personId == _personId) ? _personId : null;
    final shown = selected == null ? persons : persons.where((r) => r.person.personId == selected).toList();

    final docs = [for (final r in shown) (r, ref.watch(documentsProvider(r.person.personId)))];
    final loading = docs.any((d) => d.$2.isLoading && !d.$2.hasValue);
    final failed = docs.where((d) => d.$2.hasError).length;
    final all = [
      for (final (r, value) in docs)
        for (final d in value.value ?? const <MedicalDocument>[]) (r, d),
    ];
    final ids = {for (final (_, d) in all) d.id};
    final matching = filterDocuments(
      [for (final (_, d) in all) d],
      category: _category,
      query: _query,
    ).map((d) => d.id).toSet();
    final list = [
      for (final e in all)
        if (matching.contains(e.$2.id)) e,
    ]..sort((a, b) => b.$2.examDate.compareTo(a.$2.examDate));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Documentos'),
        actions: [
          if (selected != null)
            IconButton(
              tooltip: 'Ver papelera',
              icon: const Icon(Symbols.delete_outline),
              onPressed: () => context.push('/persona/$selected/documentos?papelera=1'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'family-documents-add',
        // La hoja + de siempre, con la persona filtrada ya elegida.
        onPressed: () => showAddSheet(context, personId: selected),
        icon: const Icon(Symbols.add),
        label: const Text('Agregar'),
      ),
      body: Column(
        children: [
          if (persons.length > 1)
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    child: ChoiceChip(
                      label: const Text('Todos'),
                      selected: selected == null,
                      onSelected: (_) => setState(() => _personId = null),
                    ),
                  ),
                  for (final r in persons)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                      child: ChoiceChip(
                        label: Text(r.person.fullName.split(' ').first),
                        selected: selected == r.person.personId,
                        onSelected: (s) => setState(() => _personId = s ? r.person.personId : null),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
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
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  child: ChoiceChip(
                    label: const Text('Todas'),
                    selected: _category == null,
                    onSelected: (_) => setState(() => _category = null),
                  ),
                ),
                for (final c in documentCatalog)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    child: ChoiceChip(
                      label: Text(c.label),
                      selected: _category == c.id,
                      onSelected: (s) => setState(() => _category = s ? c.id : null),
                    ),
                  ),
              ],
            ),
          ),
          if (failed > 0)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: InlineError('No se pudieron cargar los documentos de alguien. Revisa tu conexión.'),
            ),
          Expanded(
            child: persons.isEmpty || (loading && list.isEmpty)
                ? const LoadingState()
                : list.isEmpty
                ? EmptyState(
                    icon: Symbols.folder_open,
                    title: ids.isEmpty ? 'Aún no hay documentos' : 'Nada coincide con la búsqueda',
                    message: ids.isEmpty ? 'Usa "Agregar" para subir el primero.' : null,
                  )
                : PagedListView(
                    key: ValueKey((selected, _category, _query)),
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final (r, d) = list[i];
                      final pdf = d.files.isNotEmpty && d.files.first.isPdf;
                      return RecordTile(
                        leading: PersonAvatar(name: r.person.fullName, colorIndex: r.colorIndex, radius: 16),
                        title: d.title,
                        subtitleParts: [
                          if (selected == null) r.person.fullName.split(' ').first,
                          d.categoryInfo.label,
                          '${d.examDate.day}/${d.examDate.month}/${d.examDate.year}',
                          if (pdf) 'PDF',
                          if (d.status == DocumentStatus.uploading) 'subiendo…',
                          if (d.status == DocumentStatus.error) 'error al subir',
                        ],
                        sensitive: d.categoryInfo.sensitivity == Sensitivity.high,
                        onTap: d.status != DocumentStatus.ready
                            ? null
                            : () => context.push('/persona/${r.person.personId}/documentos/${d.id}'),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
