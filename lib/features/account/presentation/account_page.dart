import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/account_repository.dart';
import 'my_data_export.dart';
import '../../../core/app_info.dart';
import '../../../core/design/design.dart';
import '../../../core/flavor.dart';

final accountRepositoryProvider = Provider<AccountRepository>((ref) => AccountRepository());

/// "Mis datos y cuenta" (Fase 6.5, D27): derechos del titular (Ley 1581).
class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});

  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  String? _progress;

  void _say(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _download() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Descargar mis datos',
      message: 'Se arma un archivo .zip con tu historia y las que administras: resumen en PDF, '
            'historia en FHIR, documentos originales, notas de voz y quién tiene acceso.\n\n'
            'Incluye los documentos sensibles (salud mental, genética…). Guárdalo en un lugar seguro y '
            'compártelo solo con quien confíes.',
      confirmLabel: 'Preparar archivo',
    );
    if (!ok) return;
    setState(() => _progress = 'Preparando…');
    try {
      await exportMyData(ref, onProgress: (done, total, label) {
        if (mounted) setState(() => _progress = done < total ? 'Historia ${done + 1} de $total: $label' : 'Terminando…');
      });
    } catch (e) {
      // Solo el tipo de error (invariante 4).
      debugPrint('Descargar mis datos falló: ${e.runtimeType}');
      _say('No se pudo preparar el archivo. Revisa tu conexión e inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _delete() async {
    setState(() => _progress = 'Revisando qué se borraría…');
    DeletionPlan plan;
    try {
      plan = await ref.read(accountRepositoryProvider).plan();
    } on AccountException catch (e) {
      _say(e.message);
      return;
    } finally {
      if (mounted) setState(() => _progress = null);
    }
    if (!mounted) return;
    final confirmed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _DeleteConfirmPage(plan: plan)));
    if (confirmed != true || !mounted) return;
    final authed = await ref.read(deviceAuthenticatorProvider)
        .authenticate(reason: 'Confirma que quieres eliminar tu cuenta de MedFile');
    if (!authed) {
      _say('No se confirmó tu identidad. No se borró nada.');
      return;
    }
    setState(() => _progress = 'Eliminando tu cuenta…');
    try {
      await ref.read(accountRepositoryProvider).deleteAccount();
      await ref.read(authRepositoryProvider).signOut(); // la sesión ya no existe en el servidor
    } on AccountException catch (e) {
      _say(e.message);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final busy = _progress != null;
    final info = ref.watch(appInfoProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mis datos y cuenta')),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Tus datos son tuyos. Puedes llevarte una copia completa o eliminar tu cuenta cuando quieras.',
              style: text.bodyMedium),
        ),
        if (busy) ...[
          const LinearProgressIndicator(),
          Padding(padding: const EdgeInsets.all(16), child: Text(_progress!)),
        ],
        const SectionHeader(title: 'Tus datos'),
        ListTile(
          leading: const Icon(Symbols.download),
          title: const Text('Descargar mis datos'),
          subtitle: const Text('Un .zip con tus historias, documentos y notas de voz'),
          onTap: busy ? null : _download,
        ),
        const SectionHeader(title: 'Tu cuenta'),
        ListTile(
          leading: Icon(Symbols.delete_forever, color: Theme.of(context).colorScheme.error),
          title: Text('Eliminar mi cuenta', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          subtitle: const Text('Borra tu historia y tu cuenta de inmediato. No se puede deshacer.'),
          onTap: busy ? null : _delete,
        ),
        // Solo en desarrollo: a qué proyecto de Firebase apunta la app (antes estaba en Inicio).
        if (info.flavor == Flavor.dev)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.screen),
            child: Text(
              'Ambiente: ${info.flavor.name} · Firebase: ${info.firebaseProjectId}',
              style: text.bodySmall,
            ),
          ),
      ]),
    );
  }
}

class _DeleteConfirmPage extends StatefulWidget {
  const _DeleteConfirmPage({required this.plan});
  final DeletionPlan plan;

  @override
  State<_DeleteConfirmPage> createState() => _DeleteConfirmPageState();
}

class _DeleteConfirmPageState extends State<_DeleteConfirmPage> {
  final _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final error = Theme.of(context).colorScheme.error;
    final p = widget.plan;
    return Scaffold(
      appBar: AppBar(title: const Text('Eliminar mi cuenta')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Se borra de inmediato y no se puede recuperar. Si quieres una copia, descarga tus datos antes.',
            style: text.bodyLarge),
        const SizedBox(height: 16),
        Text('Se borran estas historias, con sus documentos y notas de voz', style: text.titleMedium),
        for (final e in p.deleted)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Symbols.delete_outline, color: error),
            title: Text(e.fullName),
            subtitle: Text(e.reasonLabel),
          ),
        if (p.kept.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Siguen (solo pierdes el acceso)', style: text.titleMedium),
          for (final e in p.kept)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Symbols.person_outline),
              title: Text(e.fullName),
              subtitle: const Text('Tiene su propia cuenta u otro responsable'),
            ),
        ],
        const SizedBox(height: 8),
        Text('También se borran tu acceso a otras historias, los enlaces y accesos de software de estas historias, '
            'tu verificación de identidad y tu inicio de sesión. Queda solo un registro sin nombre de que '
            'pediste la eliminación.', style: text.bodySmall),
        const SizedBox(height: 16),
        TextField(
          controller: _word,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Escribe ELIMINAR para confirmar'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: error),
          onPressed: _word.text.trim().toUpperCase() == 'ELIMINAR' ? () => Navigator.pop(context, true) : null,
          child: const Text('Eliminar mi cuenta y estas historias'),
        ),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
      ]),
    );
  }
}
