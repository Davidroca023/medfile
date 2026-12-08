import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../documents/presentation/documents_providers.dart';
import '../../household/presentation/household_providers.dart';
import '../data/proposals_repository.dart';
import '../domain/ai_proposal.dart';
import '../../../core/design/components/async_view.dart';
import '../../../core/design/components/proposal_card.dart';
import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/clinical_providers.dart';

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proposals = ref.watch(pendingProposalsProvider(personId));
    return Scaffold(
      appBar: AppBar(title: const Text('Por revisar')),
      body: AsyncView(
        value: proposals,
        errorMessage: 'No se pudieron cargar las propuestas.',
        onRetry: () => ref.invalidate(pendingProposalsProvider(personId)),
        isEmpty: (list) => list.isEmpty,
        emptyMessage: 'No hay nada pendiente por revisar.',
        data: (list) => ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            const Padding(padding: EdgeInsets.all(16), child: Text(reviewIntro)),
            PersonReviewItems(personId: personId, proposals: list),
          ],
        ),
      ),
    );
  }
}

const reviewIntro =
    'Estos datos vienen de la lectura con IA de tus documentos o de un archivo FHIR que '
    'importaste. Pueden tener errores: confirma solo lo correcto.';

/// Las propuestas de una persona agrupadas por documento o archivo de origen. La usan
/// Por revisar de una persona y Por revisar de toda la familia (Fase 4.4).
class PersonReviewItems extends ConsumerWidget {
  const PersonReviewItems({super.key, required this.personId, required this.proposals});
  final String personId;
  final List<AiProposal> proposals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(documentsProvider(personId)).value ?? const [];
    final titleOf = {for (final d in docs) d.id: d.title};
    final byDoc = <String, List<AiProposal>>{};
    for (final p in proposals) {
      byDoc.putIfAbsent(p.documentId, () => []).add(p);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in byDoc.entries) ...[
          if (e.value.first.isImport)
            ListTile(
              leading: const Icon(Symbols.file_download),
              title: Text(e.value.first.sourceLabel ?? 'Archivo FHIR'),
              subtitle: const Text('Archivo FHIR importado'),
            )
          else
            ListTile(
              leading: const Icon(Symbols.description),
              title: Text(titleOf[e.key] ?? 'Documento'),
              trailing: TextButton(
                onPressed: () => context.push('/persona/$personId/documentos/${e.key}'),
                child: const Text('Ver documento'),
              ),
            ),
          for (final p in e.value)
            _ProposalItem(
              key: ValueKey(p.id),
              personId: personId,
              proposal: p,
              origin: p.isImport ? (p.sourceLabel ?? 'Archivo FHIR') : (titleOf[p.documentId] ?? 'Documento'),
            ),
        ],
      ],
    );
  }
}

/// Una propuesta con sus tres acciones en la misma tarjeta (Fase 2.4). Mismas llamadas que antes:
/// - Descartar: ProposalsRepository.reject.
/// - Corregir: laboratorio → diálogo de valor y unidad + acceptLabResult; resto → formulario lleno
///   (al guardar, el formulario marca la propuesta como aceptada).
/// - Confirmar: laboratorio → acceptLabResult con los valores propuestos; resto → lo mismo que
///   "Guardar" en el formulario sin cambios (ClinicalRepository.save + markAccepted).
class _ProposalItem extends ConsumerStatefulWidget {
  const _ProposalItem({super.key, required this.personId, required this.proposal, required this.origin});
  final String personId;
  final AiProposal proposal;
  final String origin;

  @override
  ConsumerState<_ProposalItem> createState() => _ProposalItemState();
}

class _ProposalItemState extends ConsumerState<_ProposalItem> {
  bool _busy = false;

  AiProposal get p => widget.proposal;
  String get personId => widget.personId;

  Future<void> _run(Future<void> Function(ScaffoldMessengerState messenger) action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action(messenger);
    } on ClinicalException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${e.message} Usa "Corregir" para completarlo.')));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() => _run((messenger) async {
    final repo = ref.read(proposalsRepositoryProvider);
    if (p.type == ProposalType.labResult) {
      await repo.acceptLabResult(personId, p);
      messenger.showSnackBar(const SnackBar(content: Text('Resultado guardado como verificado.')));
      return;
    }
    final rt = p.type.recordType!;
    final id = await ref
        .read(clinicalRepositoryProvider)
        .save(personId, rt, p.toFormValues(), sourceDocId: p.isImport ? null : p.documentId);
    await repo.markAccepted(personId, p.id, 'persons/$personId/${rt.collection}/$id');
    messenger.showSnackBar(SnackBar(content: Text('Guardado en ${rt.plural}.')));
  });

  Future<void> _edit() async {
    if (p.type == ProposalType.labResult) {
      final edited = await showDialog<(double?, String?)>(
        context: context,
        builder: (_) => _LabDialog(proposal: p),
      );
      if (edited == null || !mounted) return;
      await _run((messenger) async {
        await ref
            .read(proposalsRepositoryProvider)
            .acceptLabResult(personId, p, value: edited.$1, unit: edited.$2);
        messenger.showSnackBar(const SnackBar(content: Text('Resultado guardado como verificado.')));
      });
      return;
    }
    // Abre el formulario del registro ya lleno, para corregir antes de guardar.
    await context.push(
      '/persona/$personId/registros/${p.type.recordType!.name}/nuevo',
      extra: {
        'prefill': p.toFormValues(),
        'proposalId': p.id,
        'sourceDocId': p.isImport ? null : p.documentId,
      },
    );
  }

  Future<void> _discard() => _run((_) => ref.read(proposalsRepositoryProvider).reject(personId, p.id));

  @override
  Widget build(BuildContext context) => ProposalCard(
    kindLabel: p.type.label,
    imported: p.isImport,
    title: p.title,
    summary: p.summary,
    origin: widget.origin,
    busy: _busy,
    onConfirm: _confirm,
    onEdit: _edit,
    onDiscard: _discard,
  );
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
          TextField(
            controller: _unit,
            decoration: const InputDecoration(labelText: 'Unidad'),
          ),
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
