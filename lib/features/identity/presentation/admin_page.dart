import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../domain/identity_check.dart';
import 'identity_providers.dart';
import '../../../core/design/components/async_view.dart';

void _toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Panel del administrador de MedFile (D25): identidades, entidades y software.
/// Solo aparece para cuentas con documento admins/{uid}; las reglas y el servidor lo exigen igual.
class AdminPage extends ConsumerWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider).value ?? false;
    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Administración')),
        body: const Center(child: Text('Esta sección es solo para el administrador de MedFile.')),
      );
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Administración'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Personas'),
              Tab(text: 'Entidades'),
              Tab(text: 'Software'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [AdminIdentityList(), AdminOrganizationsList(), AdminSoftwareList()],
        ),
      ),
    );
  }
}

// ---------- Personas (nivel 2) ----------

class AdminIdentityList extends ConsumerWidget {
  const AdminIdentityList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingChecksProvider);
    return AsyncView(
      value: pending,
      errorMessage: 'No se pudo cargar.',
      errorMessageFor: (e) => 'No se pudo cargar (${e.runtimeType}).',
      onRetry: () => ref.invalidate(pendingChecksProvider),
      isEmpty: (list) => list.isEmpty,
      emptyMessage: 'No hay solicitudes pendientes.',
      data: (list) => ListView(
        children: [
          for (final c in list)
            ListTile(
              leading: const Icon(Symbols.person_search),
              title: Text(c.fullName),
              subtitle: Text(
                '${c.idType} ${c.idNumber}'
                '${c.submittedAt == null ? '' : ' · enviada el ${c.submittedAt!.day}/${c.submittedAt!.month}'}',
              ),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => IdentityReviewPage(check: c))),
            ),
        ],
      ),
    );
  }
}

class IdentityReviewPage extends ConsumerStatefulWidget {
  const IdentityReviewPage({super.key, required this.check});
  final PendingIdentityCheck check;

  @override
  ConsumerState<IdentityReviewPage> createState() => _IdentityReviewPageState();
}

class _IdentityReviewPageState extends ConsumerState<IdentityReviewPage> {
  bool _busy = false;

  Future<void> _decide(bool approve) async {
    String? reason;
    if (!approve) {
      reason = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(title: Text('Motivo del rechazo (lo verá la persona)')),
              for (final e in rejectReasons.entries)
                ListTile(title: Text(e.value), onTap: () => Navigator.pop(ctx, e.key)),
            ],
          ),
        ),
      );
      if (reason == null) return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(identityRepositoryProvider)
          .review(uid: widget.check.uid, approve: approve, reason: reason);
      if (!mounted) return;
      _toast(context, approve ? 'Aprobada. Las fotos se borraron.' : 'Rechazada. Las fotos se borraron.');
      Navigator.pop(context);
    } on IdentityException catch (e) {
      if (mounted) _toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.check;
    return Scaffold(
      appBar: AppBar(title: const Text('Revisar identidad')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(c.fullName, style: Theme.of(context).textTheme.titleLarge),
          Text('Documento en la ficha: ${c.idType} ${c.idNumber}'),
          const SizedBox(height: 8),
          const Text(
            'Compara: el nombre y el número coinciden con el documento, y la cara del documento '
            'con la selfie. Las fotos se muestran solo en memoria y se borran al decidir.',
          ),
          for (final (file, label) in const [
            ('front.jpg', 'Documento por delante'),
            ('back.jpg', 'Documento por detrás'),
            ('selfie.jpg', 'Selfie'),
          ]) ...[
            const SizedBox(height: 16),
            Text(label, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            _Photo(load: () => ref.read(identityRepositoryProvider).photo(c, file)),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _decide(false),
                  child: const Text('Rechazar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : () => _decide(true),
                  child: const Text('Aprobar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Photo extends StatefulWidget {
  const _Photo({required this.load});
  final Future<Uint8List?> Function() load;

  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late final Future<Uint8List?> _future = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _future,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
      }
      final bytes = snap.data;
      if (bytes == null) return const Text('No se pudo cargar la foto.');
      return InteractiveViewer(
        child: Image.memory(bytes, fit: BoxFit.contain, semanticLabel: 'Foto para revisión'),
      );
    },
  );
}

// ---------- Entidades (nivel 3) ----------

const orgTypeLabels = {'IPS': 'IPS (clínica, hospital, consultorio)', 'EPS': 'EPS', 'lab': 'Laboratorio'};
const adminStatusLabels = {
  'pending': 'Pendiente',
  'verified': 'Verificada',
  'rejected': 'Rechazada',
  'suspended': 'Suspendido',
};

class AdminOrganizationsList extends ConsumerWidget {
  const AdminOrganizationsList({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final nit = TextEditingController();
    var type = 'IPS';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Nueva entidad'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              TextField(
                controller: nit,
                decoration: const InputDecoration(
                  labelText: 'NIT con dígito de verificación',
                  hintText: '900123456-7',
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                items: [
                  for (final e in orgTypeLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => type = v ?? type),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (!validNit(nit.text)) {
      _toast(context, 'El NIT no es válido: revisa el dígito de verificación.');
      return;
    }
    try {
      await ref
          .read(identityRepositoryProvider)
          .saveOrganization(name: name.text.trim(), nit: nit.text, type: type);
    } on IdentityException catch (e) {
      if (context.mounted) _toast(context, e.message);
    }
  }

  Future<void> _setStatus(BuildContext context, WidgetRef ref, Organization o) =>
      showOrganizationStatusSheet(context, ref, o);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orgs = ref.watch(organizationsProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref),
        icon: const Icon(Symbols.add_business),
        label: const Text('Entidad'),
      ),
      body: AsyncView(
        value: orgs,
        errorMessage: 'No se pudo cargar.',
        errorMessageFor: (e) => 'No se pudo cargar (${e.runtimeType}).',
        onRetry: () => ref.invalidate(organizationsProvider),
        isEmpty: (list) => list.isEmpty,
        emptyMessage: 'Aún no hay entidades.',
        data: (list) => ListView(
          children: [
            for (final o in list)
              ListTile(
                leading: Icon(o.status == 'verified' ? Symbols.verified : Symbols.apartment),
                title: Text(o.name),
                subtitle: Text(
                  '${orgTypeLabels[o.type] ?? o.type} · NIT ${o.nit} · ${adminStatusLabels[o.status] ?? o.status}',
                ),
                onTap: () => _setStatus(context, ref, o),
              ),
          ],
        ),
      ),
    );
  }
}

/// Cambiar el estado de una entidad (también desde la bandeja del portal, Fase 5.2).
Future<void> showOrganizationStatusSheet(BuildContext context, WidgetRef ref, Organization o) async {
  final status = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(o.name),
            subtitle: Text('NIT ${o.nit}. Confírmalo en el RUES (rues.org.co) antes de verificar.'),
          ),
          ListTile(
            leading: const Icon(Symbols.verified),
            title: const Text('Verificada'),
            onTap: () => Navigator.pop(ctx, 'verified'),
          ),
          ListTile(
            leading: const Icon(Symbols.block),
            title: const Text('Rechazada'),
            onTap: () => Navigator.pop(ctx, 'rejected'),
          ),
          ListTile(
            leading: const Icon(Symbols.hourglass_top),
            title: const Text('Pendiente'),
            onTap: () => Navigator.pop(ctx, 'pending'),
          ),
        ],
      ),
    ),
  );
  if (status == null) return;
  try {
    await ref.read(identityRepositoryProvider).setOrganizationStatus(o.id, status);
  } on IdentityException catch (e) {
    if (context.mounted) _toast(context, e.message);
  }
}

// ---------- Software (D23) ----------

class AdminSoftwareList extends ConsumerWidget {
  const AdminSoftwareList({super.key});

  Future<void> _setStatus(BuildContext context, WidgetRef ref, ApiClientInfo c) =>
      showApiClientStatusSheet(context, ref, c);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clients = ref.watch(apiClientsProvider);
    return AsyncView(
      value: clients,
      errorMessage: 'No se pudo cargar.',
      errorMessageFor: (e) => 'No se pudo cargar (${e.runtimeType}).',
      onRetry: () => ref.invalidate(apiClientsProvider),
      isEmpty: (list) => list.isEmpty,
      emptyMessage: 'No hay software registrado.',
      data: (list) => ListView(
        children: [
          for (final c in list)
            ListTile(
              leading: Icon(c.status == 'verified' ? Symbols.verified : Symbols.computer),
              title: Text(c.name),
              subtitle: Text(
                [
                  if (c.nit != null && c.nit!.isNotEmpty) 'NIT ${c.nit}',
                  adminStatusLabels[c.status] ?? c.status,
                ].join(' · '),
              ),
              onTap: () => _setStatus(context, ref, c),
            ),
        ],
      ),
    );
  }
}

/// Verificar o suspender un software (también desde la bandeja del portal, Fase 5.2).
Future<void> showApiClientStatusSheet(BuildContext context, WidgetRef ref, ApiClientInfo c) async {
  final status = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(c.name), subtitle: Text(c.nit == null ? c.id : 'NIT ${c.nit}')),
          ListTile(
            leading: const Icon(Symbols.verified),
            title: const Text('Verificado'),
            onTap: () => Navigator.pop(ctx, 'verified'),
          ),
          ListTile(
            leading: const Icon(Symbols.block),
            title: const Text('Suspendido'),
            subtitle: const Text('Corta de inmediato todos sus accesos'),
            onTap: () => Navigator.pop(ctx, 'suspended'),
          ),
        ],
      ),
    ),
  );
  if (status == null) return;
  try {
    await ref.read(identityRepositoryProvider).setApiClientStatus(c.id, status);
  } on IdentityException catch (e) {
    if (context.mounted) _toast(context, e.message);
  }
}
