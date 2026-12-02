import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../household/presentation/household_providers.dart';
import '../data/ai_repository.dart';

final aiRepositoryProvider = Provider((ref) => AiRepository());

/// ¿La lectura con IA está activada en el núcleo del usuario?
final aiEnabledProvider = StreamProvider.autoDispose<bool>((ref) {
  final hid = ref.watch(householdIdProvider).value;
  if (hid == null) return Stream.value(false);
  return ref.watch(aiRepositoryProvider).watchEnabled(hid);
});

/// Texto de consentimiento que se muestra antes de activar la IA (versión 2026-12-02).
const aiConsentText =
    'Al activar la lectura con IA, el texto de los documentos que tú elijas se envía a Anthropic '
    '(empresa en EE. UU.) para proponer datos como resultados de laboratorio, diagnósticos, '
    'medicamentos, alergias y vacunas.\n\n'
    '• Antes de enviarlo, MedFile reemplaza nombres, documentos de identidad, teléfonos, correos y direcciones.\n'
    '• Nunca se envían fotos, solo texto. Los documentos sensibles (salud mental, genética) no se envían salvo que lo pidas.\n'
    '• Anthropic no usa estos datos para entrenar modelos y los borra a los 30 días.\n'
    '• Todo lo que proponga la IA queda "sin verificar" hasta que tú lo revises.\n'
    '• Es opcional: MedFile funciona igual sin IA y puedes desactivarla cuando quieras.';

/// Pide confirmación explícita y activa o desactiva la IA para el núcleo.
Future<void> toggleAi(BuildContext context, WidgetRef ref, bool enable) async {
  final hid = ref.read(householdIdProvider).value;
  if (hid == null) return;
  if (enable) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Activar lectura con IA'),
        content: const SingleChildScrollView(child: Text(aiConsentText)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No, gracias')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Acepto y activo')),
        ],
      ),
    );
    if (ok != true) return;
  }
  try {
    await ref.read(aiRepositoryProvider).setEnabled(hid, enable);
  } on AiException catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
  }
}
