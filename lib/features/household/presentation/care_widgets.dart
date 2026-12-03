import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/presentation/auth_providers.dart';
import '../../documents/domain/medical_document.dart';
import '../../documents/presentation/documents_providers.dart';
import '../../documents/presentation/file_source.dart';
import '../domain/household.dart';
import 'household_providers.dart';
import 'person_form.dart';

String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';

/// Fundamento del cuidado (D19).
const careBases = {
  'explicit_consent': ('Consentimiento firmado', 'El adulto firmó que lo acompañes con su salud.'),
  'legal_support': ('Acuerdo de apoyo (Ley 1996 de 2019)', 'Acuerdo ante notaría o centro de conciliación, o '
      'adjudicación judicial de apoyos.'),
};

/// Pide la foto o el PDF del respaldo, lo guarda como documento sensible y lo adjunta al cuidado.
/// Devuelve true si quedó adjunto.
Future<bool> uploadCareEvidence(BuildContext context, WidgetRef ref, {required String personId}) async {
  final source = await showModalBottomSheet<FileSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(title: Text('Respaldo del cuidado'), subtitle: Text('Se guarda como documento sensible y nunca se comparte.')),
        ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Tomar foto'),
            onTap: () => Navigator.pop(ctx, FileSource.camera)),
        ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(ctx, FileSource.gallery)),
        ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: const Text('Elegir un PDF'),
            onTap: () => Navigator.pop(ctx, FileSource.pdf)),
      ]),
    ),
  );
  if (source == null || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final file = await ref.read(appLockProvider.notifier).withoutAutoLock(() => pickDocumentFile(source));
    if (file == null) return false;
    final docId = await ref.read(documentRepositoryProvider).upload(
          personId: personId,
          data: NewDocument(title: 'Respaldo de cuidado', category: 'respaldo_cuidado', examDate: DateTime.now()),
          file: file,
        );
    await ref.read(householdRepositoryProvider).confirmCareEvidence(personId: personId, documentId: docId);
    messenger.showSnackBar(const SnackBar(content: Text('Respaldo guardado. Ya puedes compartir su historia con el médico.')));
    return true;
  } on DocumentException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } on HouseholdException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('No se pudo guardar el respaldo. Inténtalo de nuevo.')));
  }
  return false;
}

/// En la ficha del adulto a cargo, para su cuidador: falta el respaldo o toca la revisión anual.
class CareCard extends ConsumerStatefulWidget {
  const CareCard({super.key, required this.person});
  final PersonSummary person;

  @override
  ConsumerState<CareCard> createState() => _CareCardState();
}

class _CareCardState extends ConsumerState<CareCard> {
  bool _busy = false;

  Future<void> _review() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final next = await ref.read(householdRepositoryProvider).confirmCareReview(personId: widget.person.personId);
      final d = next == null ? null : DateTime.tryParse(next);
      messenger.showSnackBar(SnackBar(
          content: Text('Revisión confirmada.${d == null ? '' : ' La próxima será el ${_fmt(d)}.'}')));
    } on HouseholdException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    if (!p.isCaregiver || p.careStatus == null) return const SizedBox.shrink();
    final due = p.careReviewDueAt;
    final daysToReview = due?.difference(DateTime.now()).inDays;
    final needsEvidence = p.careStatus == 'evidence_pending';
    final overdue = p.careStatus == 'review_overdue';
    final reviewSoon = overdue || (daysToReview != null && daysToReview <= 30);
    if (!needsEvidence && !reviewSoon) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      color: overdue ? scheme.errorContainer : scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.volunteer_activism_outlined),
            const SizedBox(width: 8),
            Text('Eres su cuidador', style: Theme.of(context).textTheme.titleMedium),
          ]),
          const SizedBox(height: 8),
          if (needsEvidence)
            const Text('Falta el respaldo (consentimiento firmado o acuerdo de apoyo). Mientras tanto puedes ver y '
                'agregar información, pero no compartirla con el médico.'),
          if (reviewSoon)
            Text(overdue
                ? 'La revisión anual venció${due == null ? '' : ' el ${_fmt(due)}'}: tienes solo lectura. '
                    'Confirma que sigues acompañándolo para recuperar el acceso.'
                : 'La revisión anual vence el ${_fmt(due!)}. Confirma que sigues acompañándolo.'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (needsEvidence)
              FilledButton.icon(
                icon: const Icon(Icons.upload_file),
                label: const Text('Subir respaldo'),
                onPressed: _busy ? null : () => uploadCareEvidence(context, ref, personId: p.personId),
              ),
            if (reviewSoon)
              FilledButton.icon(
                icon: const Icon(Icons.verified_outlined),
                label: const Text('Confirmar revisión'),
                onPressed: _busy ? null : _review,
              ),
          ]),
        ]),
      ),
    );
  }
}

/// Avisos de revisión anual en el inicio.
class CareNotices extends ConsumerWidget {
  const CareNotices({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = (ref.watch(householdNoticesProvider).value ?? const [])
        .where((n) => n.type == 'care_review' && n.adultAt.isAfter(DateTime.now().subtract(const Duration(days: 60))));
    final members = ref.watch(householdMembersProvider).value ?? const [];
    final items = [
      for (final n in notices)
        if (members.where((m) => m.personId == n.personId).firstOrNull case final m?) (n, m),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final (n, m) in items)
        Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          color: Theme.of(context).colorScheme.tertiaryContainer,
          child: ListTile(
            leading: const Icon(Icons.volunteer_activism_outlined),
            title: Text('Revisión anual del cuidado de ${m.displayName.split(' ').first}'),
            subtitle: Text(n.milestone == 0 ? 'Venció el ${_fmt(n.adultAt)}' : 'Vence el ${_fmt(n.adultAt)}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/persona/${n.personId}'),
          ),
        ),
    ]);
  }
}

/// Agrega un adulto a cargo (p. ej. un abuelo); quien lo agrega queda como su cuidador (D19).
class AddCaredAdultPage extends ConsumerStatefulWidget {
  const AddCaredAdultPage({super.key});

  @override
  ConsumerState<AddCaredAdultPage> createState() => _AddCaredAdultPageState();
}

class _AddCaredAdultPageState extends ConsumerState<AddCaredAdultPage> {
  PersonInput? _person;
  String? _basis;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    final hid = ref.read(householdIdProvider).value;
    if (hid == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pid = await ref
          .read(householdRepositoryProvider)
          .createCaredAdult(householdId: hid, person: _person!, basis: _basis!);
      if (!mounted) return;
      await uploadCareEvidence(context, ref, personId: pid);
      if (mounted) context.pushReplacement('/persona/$pid');
    } on HouseholdException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'No se pudo agregar la persona. Revisa tu conexión e inténtalo de nuevo.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Agregar un adulto a cargo')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Para un adulto que acompañas con su salud, por ejemplo un abuelo. Serás su cuidador: podrás ver, '
                'agregar información y compartirla con su médico. Si tiene su propia cuenta, es mejor que él te dé '
                'acceso desde su ficha.', style: textTheme.bodyLarge),
            const SizedBox(height: 24),
            PersonFormFields(nameLabel: 'Nombre completo', onChanged: (p) => setState(() => _person = p)),
            const SizedBox(height: 24),
            Text('¿Qué te respalda como cuidador?', style: textTheme.titleMedium),
            RadioGroup<String>(
              groupValue: _basis,
              onChanged: (v) => setState(() => _basis = v),
              child: Column(children: [
                for (final e in careBases.entries)
                  RadioListTile<String>(value: e.key, title: Text(e.value.$1), subtitle: Text(e.value.$2)),
              ]),
            ),
            Text('Después te pediremos la foto o el PDF de ese documento. Cada año la app te pedirá confirmar que '
                'sigues acompañándolo.', style: textTheme.bodySmall),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _person != null && _basis != null && !_busy ? _submit : null,
              child: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Agregar y subir respaldo'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Resumen del cuidado para el cuidador: ver o reemplazar el respaldo y renovar la revisión cuando quiera.
class CareSummaryTile extends ConsumerWidget {
  const CareSummaryTile({super.key, required this.person});
  final PersonSummary person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = person;
    if (!p.isCaregiver || p.careStatus == null) return const SizedBox.shrink();
    final due = p.careReviewDueAt;
    return ListTile(
      leading: const Icon(Icons.volunteer_activism_outlined),
      title: const Text('Cuidado y respaldo'),
      subtitle: Text([
        p.careEvidenceDocId == null ? 'Respaldo pendiente' : 'Respaldo cargado',
        if (due != null) 'próxima revisión: ${_fmt(due)}',
      ].join(' · ')),
      trailing: PopupMenuButton<String>(
        tooltip: 'Opciones del cuidado',
        onSelected: (v) async {
          switch (v) {
            case 'view':
              context.push('/persona/${p.personId}/documentos/${p.careEvidenceDocId}');
            case 'replace':
              await uploadCareEvidence(context, ref, personId: p.personId);
            case 'renew':
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('¿Renovar la revisión?'),
                  content: const Text('Confirmas que sigues acompañándolo con su salud. '
                      'La próxima revisión será en un año.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
                  ],
                ),
              );
              if (ok != true || !context.mounted) return;
              final messenger = ScaffoldMessenger.of(context);
              try {
                final next = await ref.read(householdRepositoryProvider).confirmCareReview(personId: p.personId);
                final d = next == null ? null : DateTime.tryParse(next);
                messenger.showSnackBar(SnackBar(
                    content: Text('Revisión renovada.${d == null ? '' : ' La próxima será el ${_fmt(d)}.'}')));
              } on HouseholdException catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(e.message)));
              }
          }
        },
        itemBuilder: (_) => [
          if (p.careEvidenceDocId != null) const PopupMenuItem(value: 'view', child: Text('Ver el respaldo')),
          PopupMenuItem(
              value: 'replace',
              child: Text(p.careEvidenceDocId == null ? 'Subir el respaldo' : 'Reemplazar el respaldo')),
          const PopupMenuItem(value: 'renew', child: Text('Renovar la revisión anual')),
        ],
      ),
    );
  }
}