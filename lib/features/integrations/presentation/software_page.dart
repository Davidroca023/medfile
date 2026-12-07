import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../export/domain/history_report.dart' show fmtDate;
import '../../household/presentation/household_providers.dart';
import '../data/software_repository.dart';
import '../domain/software_access.dart';
import 'qr_scan_page.dart';
import '../../../core/design/components/confirm_dialog.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/components/inline_error.dart';

final softwareRepositoryProvider = Provider<SoftwareRepository>((ref) => SoftwareRepository());

final softwareAccessProvider = FutureProvider.autoDispose.family<List<SoftwareAccess>, String>(
    (ref, personId) => ref.read(softwareRepositoryProvider).list(personId));

final accessLogProvider = FutureProvider.autoDispose.family<List<AccessLogEntry>, String>(
    (ref, personId) => ref.read(softwareRepositoryProvider).accessLog(personId));

/// Software del consultorio (D23): conectar con un código, ver y revocar accesos, y quién vio la historia.
class SoftwarePage extends ConsumerWidget {
  const SoftwarePage({super.key, required this.personId});
  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId)).value;
    final accesses = ref.watch(softwareAccessProvider(personId));
    final log = ref.watch(accessLogProvider(personId));
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Software del consultorio')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Symbols.link),
        label: const Text('Conectar software'),
        onPressed: () => _connect(context, ref, person?.fullName.split(' ').first ?? 'esta persona'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(softwareAccessProvider(personId));
          ref.invalidate(accessLogProvider(personId));
        },
        child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Si el médico usa un sistema de historia clínica compatible con MedFile, ese sistema te mostrará un '
              'código y un QR. Escanéalo o escribe el código para que pueda leer la historia, solo lo que tú elijas y por el tiempo que '
              'elijas. Puedes revocarlo cuando quieras.',
              style: text.bodyMedium,
            ),
          ),
          ListTile(title: Text('Conectado ahora', style: text.titleMedium)),
          ...accesses.when(
            loading: () => [const ListTile(title: LinearProgressIndicator())],
            error: (e, _) => [ListTile(title: Text('$e'))],
            data: (list) => list.isEmpty
                ? [const ListTile(title: Text('Ningún software tiene acceso.'))]
                : [
                    for (final a in list)
                      ListTile(
                        leading: const Icon(Symbols.computer),
                        title: Text(a.title),
                        subtitle: Text([
                          a.sectionsLabel,
                          if (a.validUntil != null) 'hasta ${fmtDate(a.validUntil)}',
                        ].join('\n')),
                        isThreeLine: true,
                        trailing: TextButton(onPressed: () => _revoke(context, ref, a), child: const Text('Revocar')),
                      ),
                  ],
          ),
          const Divider(),
          ListTile(
            title: Text('Quién vio la historia', style: text.titleMedium),
            subtitle: const Text('Aperturas de enlaces y consultas de software (últimas 100)'),
          ),
          ...log.when(
            loading: () => [const ListTile(title: LinearProgressIndicator())],
            error: (e, _) => [ListTile(title: Text('$e'))],
            data: (entries) => entries.isEmpty
                ? [const ListTile(title: Text('Nadie la ha consultado todavía.'))]
                : [
                    for (final e in entries)
                      ListTile(
                        dense: true,
                        leading: Icon(e.kind == 'client' ? Symbols.computer : Symbols.qr_code_2),
                        title: Text(e.who),
                        subtitle: Text('${e.whatLabel}\n${fmtDate(e.at)} '
                            '${e.at.hour.toString().padLeft(2, '0')}:${e.at.minute.toString().padLeft(2, '0')}'),
                        isThreeLine: true,
                      ),
                  ],
          ),
        ]),
      ),
    );
  }

  Future<void> _connect(BuildContext context, WidgetRef ref, String name) async {
    final code = await showDialog<String>(context: context, builder: (_) => const _CodeDialog());
    if (code == null || !context.mounted) return;
    final repo = ref.read(softwareRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final request = await repo.lookup(code);
      if (!context.mounted) return;
      final approved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _ApprovalSheet(personId: personId, name: name, code: code, request: request),
      );
      if (approved == true) {
        ref.invalidate(softwareAccessProvider(personId));
        messenger.showSnackBar(SnackBar(content: Text('Listo: ${request.clientName} ya puede leer lo que elegiste.')));
      }
    } on SoftwareException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _revoke(BuildContext context, WidgetRef ref, SoftwareAccess a) async {
    final ok = await showConfirmDialog(
      context,
      title: '¿Revocar el acceso de ${a.clientName}?',
      message: 'Dejará de poder leer la historia de inmediato. Lo que ya importó en su sistema '
            'queda allá: si quieres que lo borre, pídeselo al consultorio.',
      confirmLabel: 'Revocar',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(softwareRepositoryProvider).revoke(personId, a.consentId);
      ref.invalidate(softwareAccessProvider(personId));
      messenger.showSnackBar(const SnackBar(content: Text('Acceso revocado.')));
    } on SoftwareException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();
  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Código del consultorio'),
        content: TextField(
          controller: _code,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: 'Código (p. ej. BCDF-GHJK)',
            errorText: _error,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Symbols.qr_code_scanner),
            label: const Text('Escanear QR'),
            onPressed: () async {
              final scanned = await Navigator.of(context)
                  .push<String>(MaterialPageRoute(builder: (_) => const QrScanPage()));
              if (scanned != null && context.mounted) Navigator.pop(context, scanned);
            },
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final c = normalizeSoftwareCode(_code.text);
              if (c == null) {
                setState(() => _error = 'Son 8 letras, como aparecen en la pantalla del consultorio.');
              } else {
                Navigator.pop(context, c);
              }
            },
            child: const Text('Continuar'),
          ),
        ],
      );
}

class _ApprovalSheet extends ConsumerStatefulWidget {
  const _ApprovalSheet({required this.personId, required this.name, required this.code, required this.request});
  final String personId;
  final String name;
  final String code;
  final SoftwareRequest request;

  @override
  ConsumerState<_ApprovalSheet> createState() => _ApprovalSheetState();
}

class _ApprovalSheetState extends ConsumerState<_ApprovalSheet> {
  final _sections = {...softwareSections.keys};
  bool _files = false;
  bool _sensitive = false;
  int _days = 30;
  bool _busy = false;
  String? _error;

  Future<void> _decide(bool approve) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(softwareRepositoryProvider);
    try {
      if (approve) {
        await repo.approve(
          code: widget.code,
          personId: widget.personId,
          sections: _sections.toList(),
          files: _files,
          includeSensitive: _sensitive,
          days: _days,
        );
      } else {
        await repo.deny(widget.code);
      }
      if (mounted) Navigator.pop(context, approve);
    } on SoftwareException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = widget.request;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r.organization?.verified == true ? r.organization!.name : r.clientName} quiere leer la historia '
                'de ${widget.name}', style: text.titleLarge),
            const SizedBox(height: 4),
            if (r.organization case final org?) ...[
              Row(children: [
                Icon(org.verified ? Symbols.verified : Symbols.warning_amber,
                    size: 18,
                    color: org.verified
                        ? AppStatusColors.of(context).success.color
                        : AppStatusColors.of(context).warning.color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(org.verified
                      ? '${org.name}: entidad verificada por MedFile · NIT ${org.nit}'
                      : 'Dice ser la entidad con NIT ${org.nit}, que MedFile no ha verificado. '
                          'Aprueba solo si estás en ese consultorio.'),
                ),
              ]),
              const SizedBox(height: 4),
            ],
            Row(children: [
              Icon(r.verified ? Symbols.verified : Symbols.warning_amber,
                  size: 18,
                  color: r.verified
                      ? AppStatusColors.of(context).success.color
                      : AppStatusColors.of(context).warning.color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(r.verified
                    ? '${r.organization == null ? '' : 'Con el software ${r.clientName}. '}'
                        'Software verificado por MedFile${r.nit == null ? '' : ' · NIT ${r.nit}'}'
                    : 'Software sin verificar'),
              ),
            ]),
            const SizedBox(height: 16),
            Text('¿Qué puede leer?', style: text.titleMedium),
            for (final e in softwareSections.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _sections.contains(e.key),
                title: Text(e.value),
                onChanged: (v) => setState(() => v == true ? _sections.add(e.key) : _sections.remove(e.key)),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _files,
              onChanged: _sections.contains('documents') ? (v) => setState(() => _files = v) : null,
              title: const Text('Incluir los archivos (PDF e imágenes)'),
              subtitle: const Text('Si no, solo ve la lista de documentos.'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _sensitive,
              onChanged: _sections.contains('documents') ? (v) => setState(() => _sensitive = v) : null,
              title: const Text('Incluir documentos sensibles'),
              subtitle: const Text('Patología, genética, salud mental y similares. Recomendado: no.'),
            ),
            const SizedBox(height: 8),
            Text('¿Por cuánto tiempo?', style: text.titleMedium),
            RadioGroup<int>(
              groupValue: _days,
              onChanged: (v) => setState(() => _days = v ?? 30),
              child: Row(children: [
                for (final e in softwareDurations.entries)
                  Expanded(
                    child: RadioListTile<int>(contentPadding: EdgeInsets.zero, value: e.key, title: Text(e.value)),
                  ),
              ]),
            ),
            Text('Cada consulta queda registrada y puedes revocar el acceso cuando quieras. Lo que el consultorio '
                'importe a su sistema queda bajo su responsabilidad como historia clínica.', style: text.bodySmall),
            if (_error != null) ...[
              const SizedBox(height: 8),
              InlineError(_error!),
            ],
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: _busy ? null : () => _decide(false), child: const Text('Rechazar')),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy || _sections.isEmpty || !r.verified ? null : () => _decide(true),
                child: const Text('Aprobar'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
