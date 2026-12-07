import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../documents/presentation/documents_providers.dart';
import '../../household/presentation/household_providers.dart';
import '../data/proposals_repository.dart';
import '../domain/ai_proposal.dart';
import '../../../core/widgets/async_view.dart';

final proposalsRepositoryProvider = Provider((ref) => ProposalsRepository());

final pendingProposalsProvider = StreamProvider.autoDispose.family<List<AiProposal>, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  return ref.watch(proposalsRepositoryProvider).watchPending(personId);
});

/// "Por revisar": lo que propuso la IA, agrupado por documento (Fase 3.3).
/// Nada entra a la historia sin que una persona lo confirme.
class ReviewPage extends ConsumerWidget {
  const ReviewPage({super.key, required this.personId});
  final String personId;

  Future<void> _accept(BuildContext context, WidgetRef ref, AiProposal p) async {
    final messenger = ScaffoldMessenger.of(context);
    if (p.type == ProposalType.labResult) {
      final edited = await showDialog<(double?, String?)>(
        context: context,
        builder: (_) => _LabDialog(proposal: p),
      );
      if (edited == null) return;
      await ref.read(proposalsRepositoryProvider).acceptLabResult(personId, p, value: edited.$1, unit: edited.$2);
      messenger.showSnackBar(const SnackBar(content: Text('Resultado guardado como verificado.')));
      return;
    }
    // Abre el formulario del registro ya lleno, para corregir antes de guardar.
    await context.push('/persona/$personId/registros/${p.type.recordType!.name}/nuevo', extra: {
      'prefill': p.toFormValues(),
      'proposalId': p.id,
      'sourceDocId': p.isImport ? null : p.documentId,
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proposals = ref.watch(pendingProposalsProvider(personId));
    final docs = ref.watch(documentsProvider(personId)).value ?? const [];
    final titleOf = {for (final d in docs) d.id: d.title};

    return Scaffold(
      appBar: AppBar(title: const Text('Por revisar')),
      body: AsyncView(
        value: proposals,
        errorMessage: 'No se pudieron cargar las propuestas.',
        onRetry: () => ref.invalidate(pendingProposalsProvider(personId)),
        isEmpty: (list) => list.isEmpty,
        emptyMessage: 'No hay nada pendiente por revisar.',
        data: (list) {
          final byDoc = <String, List<AiProposal>>{};
          for (final p in list) {
            byDoc.putIfAbsent(p.documentId, () => []).add(p);
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Estos datos vienen de la lectura con IA de tus documentos o de un archivo FHIR que '
                    'importaste. Pueden tener errores: confirma solo lo correcto.'),
              ),
              for (final e in byDoc.entries) ...[
                if (e.value.first.isImport)
                  ListTile(
                    leading: const Icon(Icons.file_download_outlined),
                    title: Text(e.value.first.sourceLabel ?? 'Archivo FHIR'),
                    subtitle: const Text('Archivo FHIR importado'),
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(titleOf[e.key] ?? 'Documento'),
                    trailing: TextButton(
                      onPressed: () => context.push('/persona/$personId/documentos/${e.key}'),
                      child: const Text('Ver documento'),
                    ),
                  ),
                for (final p in e.value)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(p.isImport ? Icons.file_download_outlined : Icons.auto_awesome_outlined, size: 16),
                            const SizedBox(width: 6),
                            Text('${p.type.label} · ${p.isImport ? 'importado' : 'propuesto por IA'}', style: Theme.of(context).textTheme.labelMedium),
                          ]),
                          const SizedBox(height: 6),
                          Text(p.title, style: Theme.of(context).textTheme.titleMedium),
                          if (p.summary.isNotEmpty) Text(p.summary),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: () => ref.read(proposalsRepositoryProvider).reject(personId, p.id),
                                child: const Text('Descartar'),
                              ),
                              FilledButton.tonal(
                                onPressed: () => _accept(context, ref, p),
                                child: Text(p.type == ProposalType.labResult ? 'Confirmar' : 'Revisar y guardar'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _LabDialog extends StatefulWidget {
  const _LabDialog({required this.proposal});
  final AiProposal proposal;

  @override
  State<_LabDialog> createState() => _LabDialogState();
}

class _LabDialogState extends State<_LabDialog> {
  late final _value = TextEditingController(text: widget.proposal.values['value']?.toString() ?? '');
  late final _unit = TextEditingController(text: widget.proposal.values['unit']?.toString() ?? '');

  @override
  void dispose() {
    _value.dispose();
    _unit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.proposal;
    return AlertDialog(
      title: Text(p.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (p.values['valueText'] != null) Text('Resultado: ${p.values['valueText']}'),
          TextField(
            controller: _value,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor'),
          ),
          TextField(controller: _unit, decoration: const InputDecoration(labelText: 'Unidad')),
          if (p.values['refText'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Rango de referencia: ${p.values['refText']}'),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(context, (
            double.tryParse(_value.text.trim().replaceAll(',', '.')),
            _unit.text.trim().isEmpty ? null : _unit.text.trim(),
          )),
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}
