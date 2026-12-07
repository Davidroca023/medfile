import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../household/domain/household.dart';
import '../../household/presentation/household_providers.dart';
import '../../household/presentation/id_document_widgets.dart';
import '../domain/identity_check.dart';
import 'identity_providers.dart';
import '../../../core/design/components/async_view.dart';

/// Toma una foto con la cámara y la deja solo en memoria: nunca en la galería (invariante 5).
Future<Uint8List?> _takePhoto({required bool selfie}) async {
  final image = await ImagePicker().pickImage(
    source: ImageSource.camera,
    preferredCameraDevice: selfie ? CameraDevice.front : CameraDevice.rear,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 80,
    requestFullMetadata: false, // sin ubicación
  );
  if (image == null) return null;
  final bytes = await image.readAsBytes();
  try {
    await File(image.path).delete(); // el temporal que crea el sistema
  } catch (_) {}
  return bytes;
}

/// Nivel 2 (D25): documento (frente y reverso) + selfie, revisados a mano por el administrador.
class VerifyIdentityPage extends ConsumerStatefulWidget {
  const VerifyIdentityPage({super.key});

  @override
  ConsumerState<VerifyIdentityPage> createState() => _VerifyIdentityPageState();
}

class _VerifyIdentityPageState extends ConsumerState<VerifyIdentityPage> {
  final _photos = <String, Uint8List>{};
  bool _busy = false;

  Future<void> _take(String key) async {
    try {
      final bytes = await _takePhoto(selfie: key == 'selfie');
      if (bytes != null && mounted) setState(() => _photos[key] = bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('No se pudo usar la cámara (${e.runtimeType}).')));
      }
    }
  }

  Future<void> _submit(String uid) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(identityRepositoryProvider)
          .submit(uid: uid, front: _photos['front']!, back: _photos['back']!, selfie: _photos['selfie']!);
      if (!mounted) return;
      setState(_photos.clear);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enviado. Te avisaremos aquí cuando se revise.')));
    } on IdentityException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final check = ref.watch(myIdentityProvider);
    final myPid = ref.watch(myPersonIdProvider);
    final me = myPid == null ? null : ref.watch(personProvider(myPid)).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Verificar mi identidad')),
      body: AsyncView(
        value: check,
        errorMessage: 'No se pudo cargar el estado. Revisa tu conexión.',
        onRetry: () => ref.invalidate(myIdentityProvider),
        data: (c) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _StatusCard(check: c),
            const SizedBox(height: 16),
            if (!c.verified && c.status != IdentityStatus.pending) ...[
              const Text(
                'Para cuidar a un adulto o tomar el control de tu historia al cumplir 18, verificamos que '
                'eres quien dices ser. Toma tres fotos: tu documento por delante, por detrás y una selfie.',
              ),
              const SizedBox(height: 8),
              Text(
                'Las fotos no se guardan en tu galería. Solo las ve el administrador de MedFile y se borran '
                'en cuanto se revisan; queda únicamente el resultado.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              if (me == null)
                const ListTile(leading: CircularProgressIndicator(), title: Text('Cargando tu ficha…'))
              else if (me.idDocument == null || !me.idDocument!.type.adult)
                Card(
                  child: ListTile(
                    leading: const Icon(Symbols.badge),
                    title: const Text('Primero anota tu documento'),
                    subtitle: const Text('Cédula, cédula de extranjería, pasaporte o PPT.'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () => editIdDocument(context, ref, me),
                  ),
                )
              else ...[
                ListTile(
                  leading: const Icon(Symbols.badge),
                  title: Text(me.idDocument!.type.label),
                  subtitle: Text(me.idDocument!.number),
                  trailing: TextButton(onPressed: () => editIdDocument(context, ref, me), child: const Text('Cambiar')),
                ),
                for (final (key, label, icon) in const [
                  ('front', 'Documento por delante', Symbols.credit_card),
                  ('back', 'Documento por detrás', Symbols.flip),
                  ('selfie', 'Selfie', Symbols.face),
                ])
                  _PhotoSlot(label: label, icon: icon, bytes: _photos[key], onTap: _busy ? null : () => _take(key)),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy || _photos.length < 3 || uid == null ? null : () => _submit(uid),
                  icon: _busy
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Symbols.send),
                  label: const Text('Enviar para revisión'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.check});
  final IdentityCheck check;

  @override
  Widget build(BuildContext context) {
    final (icon, text) = check.verified
        ? (Symbols.verified, 'Tu identidad está verificada. Aparecerá como verificada en las historias que cuidas.')
        : switch (check.status) {
            IdentityStatus.pending => (Symbols.hourglass_top, 'Recibimos tus fotos. Están en revisión.'),
            IdentityStatus.rejected => (
              Symbols.error_outline,
              rejectReasons[check.rejectReason] ?? rejectReasons['other']!,
            ),
            IdentityStatus.expired => (Symbols.history, 'Tu solicitud venció sin revisarse. Envíala de nuevo.'),
            _ => (Symbols.shield, 'Aún no has verificado tu identidad. Es opcional por ahora.'),
          };
    return Card(
      child: ListTile(
        leading: Icon(icon, color: check.verified ? Theme.of(context).colorScheme.primary : null),
        title: Text(check.label),
        subtitle: Text(text),
      ),
    );
  }
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({required this.label, required this.icon, required this.bytes, required this.onTap});
  final String label;
  final IconData icon;
  final Uint8List? bytes;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: bytes == null
        ? Icon(icon)
        : ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.memory(bytes!, width: 48, height: 48, fit: BoxFit.cover),
          ),
    title: Text(label),
    subtitle: Text(bytes == null ? 'Toca para tomar la foto' : 'Lista. Toca para repetirla'),
    trailing: Icon(bytes == null ? Symbols.photo_camera : Symbols.check_circle_outline),
    onTap: onTap,
  );
}

/// Insignia corta para listas de acceso.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Identidad verificada con documento y selfie',
    child: Icon(Symbols.verified, size: 20, color: Theme.of(context).colorScheme.primary),
  );
}

/// Fila para la ficha propia: estado de verificación y acceso a la pantalla.
class MyIdentityTile extends ConsumerWidget {
  const MyIdentityTile({super.key, required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(myIdentityProvider).value ?? IdentityCheck.none;
    return ListTile(
      leading: Icon(c.verified ? Symbols.verified : Symbols.shield),
      title: const Text('Mi identidad'),
      subtitle: Text(c.label),
      trailing: const Icon(Symbols.chevron_right),
      onTap: onOpen,
    );
  }
}

/// Aviso suave para un cuidador sin verificar (no bloquea nada, D25).
class CaregiverVerifyHint extends ConsumerWidget {
  const CaregiverVerifyHint({super.key, required this.person, required this.onOpen});
  final PersonSummary person;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(myIdentityProvider).value;
    if (!person.isCaregiver || c == null || c.verified || c.status == IdentityStatus.pending) {
      return const SizedBox.shrink();
    }
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: const Icon(Symbols.shield),
        title: const Text('Verifica tu identidad como cuidador'),
        subtitle: const Text('Da tranquilidad a la familia. Toma 2 minutos.'),
        trailing: const Icon(Symbols.chevron_right),
        onTap: onOpen,
      ),
    );
  }
}
