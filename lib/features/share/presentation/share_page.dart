import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/app_info.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../documents/domain/document_catalog.dart';
import '../../household/presentation/household_providers.dart';
import '../data/firebase_share_repository.dart';
import '../domain/share_link.dart';
import '../../../core/design/components/confirm_dialog.dart';
import '../../../core/design/components/async_view.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/components/inline_error.dart';

final shareRepositoryProvider = Provider<ShareRepository>((ref) => FirebaseShareRepository());

final shareLinksProvider = StreamProvider.autoDispose.family<List<ShareLinkInfo>, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  return ref.watch(shareRepositoryProvider).watch(personId);
});

String _when(DateTime d) =>
    '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Compartir con el médico: enlaces/QR temporales (Fase 2.6).
class SharePage extends ConsumerWidget {
  const SharePage({super.key, required this.personId});
  final String personId;

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final link = await showModalBottomSheet<NewShareLink>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _NewLinkSheet(),
    );
    if (link == null || !context.mounted) return;
    try {
      final token = await ref.read(shareRepositoryProvider).create(personId, link);
      if (!context.mounted) return;
      final url = shareUrl(ref.read(appInfoProvider).flavor.shareBaseUrl, token);
      await showDialog<void>(context: context, builder: (_) => _LinkDialog(url: url, hours: link.hours, pin: link.pin));
    } on ShareException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _revoke(BuildContext context, WidgetRef ref, ShareLinkInfo l) async {
    final ok = await showConfirmDialog(
      context,
      title: '¿Revocar este enlace?',
      message: 'Quien lo tenga ya no podrá abrirlo.',
      confirmLabel: 'Revocar',
      destructive: true,
    );
    if (!ok) return;
    try {
      await ref.read(shareRepositoryProvider).revoke(personId, l.id);
    } on ShareException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId)).value;
    final links = ref.watch(shareLinksProvider(personId));
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: Text('Compartir${person == null ? '' : ' · ${person.fullName}'}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context, ref),
        icon: const Icon(Symbols.qr_code_2),
        label: const Text('Nuevo enlace'),
      ),
      body: AsyncView(
        value: links,
        errorMessage: 'No se pudieron cargar los enlaces.',
        onRetry: () => ref.invalidate(shareLinksProvider(personId)),
        data: (list) {
          final active = list.where((l) => l.isActive(now)).toList();
          final past = list.where((l) => !l.isActive(now)).take(10).toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Crea un enlace o QR para que un médico vea, desde su navegador y sin cuenta, '
                    'solo lo que elijas y por el tiempo que elijas. Cada apertura queda registrada.'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Enlaces activos', style: Theme.of(context).textTheme.titleMedium),
              ),
              if (active.isEmpty) const ListTile(subtitle: Text('No hay enlaces activos.')),
              for (final l in active)
                ListTile(
                  leading: Icon(l.hasPin ? Symbols.lock_outline : Symbols.link),
                  title: Text('Vence ${_when(l.expiresAt)}'),
                  subtitle: Text([
                    l.categories.contains('all')
                        ? 'Todos los documentos'
                        : l.categories.map((c) => categoryById(c).label).join(', '),
                    if (l.includeRecords) 'registros clínicos',
                    'abierto ${l.uses} de ${l.maxUses} veces',
                    if (l.lastOpenedAt != null) 'último: ${_when(l.lastOpenedAt!)}',
                  ].join(' · ')),
                  trailing: TextButton(onPressed: () => _revoke(context, ref, l), child: const Text('Revocar')),
                ),
              if (past.isNotEmpty) ...[
                const Divider(height: 32),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text('Vencidos o revocados', style: Theme.of(context).textTheme.titleMedium),
                ),
                for (final l in past)
                  ListTile(
                    dense: true,
                    leading: const Icon(Symbols.link_off),
                    title: Text(l.revoked ? 'Revocado' : 'Venció ${_when(l.expiresAt)}'),
                    subtitle: Text('abierto ${l.uses} veces'),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _NewLinkSheet extends StatefulWidget {
  const _NewLinkSheet();
  @override
  State<_NewLinkSheet> createState() => _NewLinkSheetState();
}

class _NewLinkSheetState extends State<_NewLinkSheet> {
  bool _all = true;
  final Set<String> _categories = {};
  bool _records = true;
  bool _sensitive = false;
  int _hours = 24;
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _submit() {
    final link = NewShareLink(
      categories: _all ? const ['all'] : _categories.toList(),
      includeRecords: _records,
      includeSensitive: _sensitive,
      hours: _hours,
      pin: _pin.text.trim().isEmpty ? null : _pin.text.trim(),
    );
    final error = validateShare(link);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, link);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Nuevo enlace para el médico', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Todos los documentos'),
              value: _all,
              onChanged: (v) => setState(() => _all = v),
            ),
            if (!_all)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in documentCatalog)
                    FilterChip(
                      label: Text(c.label),
                      selected: _categories.contains(c.id),
                      onSelected: (s) => setState(() => s ? _categories.add(c.id) : _categories.remove(c.id)),
                    ),
                ],
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Incluir alergias, medicamentos, diagnósticos, vacunas y síntomas'),
              value: _records,
              onChanged: (v) => setState(() => _records = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Incluir documentos sensibles'),
              subtitle: const Text('Salud mental, patología y genética. Desactivado por defecto.'),
              value: _sensitive,
              onChanged: (v) => setState(() => _sensitive = v),
            ),
            const SizedBox(height: 8),
            Text('Vigencia', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            SegmentedButton<int>(
              segments: [for (final e in shareDurations.entries) ButtonSegment(value: e.key, label: Text(e.value))],
              selected: {_hours},
              onSelectionChanged: (v) => setState(() => _hours = v.first),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pin,
              keyboardType: TextInputType.number,
              maxLength: 8,
              decoration: const InputDecoration(
                labelText: 'PIN (opcional, 4 a 8 números)',
                helperText: 'Díselo al médico en persona, no lo envíes junto con el enlace.',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) InlineError(_error!),
            const SizedBox(height: 12),
            FilledButton(onPressed: _submit, child: const Text('Crear enlace')),
          ],
        ),
      ),
    );
  }
}

class _LinkDialog extends ConsumerWidget {
  const _LinkDialog({required this.url, required this.hours, this.pin});
  final String url;
  final int hours;
  final String? pin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      title: const Text('Enlace listo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 220,
              height: 220,
              // El QR va siempre sobre blanco, también en modo oscuro, para que los lectores lo reconozcan.
              child: QrImageView(data: url, backgroundColor: AppColorSchemes.light.surfaceContainerLowest),
            ),
            const SizedBox(height: 12),
            Text('Válido por ${shareDurations[hours] ?? '$hours horas'}.'
                '${pin == null ? '' : ' Protegido con PIN.'}'),
            const SizedBox(height: 8),
            Text('Este enlace solo se muestra ahora. Si lo pierdes, crea uno nuevo.',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enlace copiado')));
            }
          },
          child: const Text('Copiar'),
        ),
        TextButton(
          // El selector de apps de Android no debe bloquear MedFile.
          onPressed: () => ref.read(appLockProvider.notifier).withoutAutoLock(() => SharePlus.instance
              .share(ShareParams(text: 'Historia clínica compartida (temporal): $url'))),
          child: const Text('Compartir'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Listo')),
      ],
    );
  }
}
