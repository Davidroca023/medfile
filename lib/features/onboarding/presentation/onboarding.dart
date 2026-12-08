import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import '../../../core/router.dart' show Routes;
import '../../ai/presentation/ai_providers.dart';

/// Primer uso en tres pasos (Fase 7.1, D37): 1) qué guarda la app y quién la ve, 2) crear el núcleo
/// con la primera persona (la pantalla de siempre), 3) la lectura con IA, opcional.
///
/// Queda en true solo en la sesión en que la cuenta acaba de crear su núcleo: así el paso 3 no
/// aparece a quien entra por invitación ni al volver a abrir la app.
final welcomeAiPendingProvider = NotifierProvider<WelcomeAiPending, bool>(WelcomeAiPending.new);

class WelcomeAiPending extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// "Paso N de 3", con una barra de avance.
class OnboardingStep extends StatelessWidget {
  const OnboardingStep({super.key, required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: 'Paso $step de 3',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Paso $step de 3', style: text.labelLarge),
            const SizedBox(height: AppSpacing.xs),
            LinearProgressIndicator(value: step / 3),
          ],
        ),
      ),
    );
  }
}

/// Paso 1: qué guarda MedFile y quién lo ve. Solo texto, sin pedir nada.
class WelcomeIntro extends StatelessWidget {
  const WelcomeIntro({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget point(IconData icon, String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleSmall),
                Text(body, style: text.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        const OnboardingStep(step: 1),
        const SizedBox(height: AppSpacing.xl),
        Semantics(header: true, child: Text('Te damos la bienvenida a MedFile', style: text.headlineSmall)),
        const SizedBox(height: AppSpacing.sm),
        Text('La historia de salud de tu familia, ordenada en un solo lugar.', style: text.bodyLarge),
        const SizedBox(height: AppSpacing.xl),
        point(
          Symbols.folder_open,
          'Qué guarda',
          'Documentos y exámenes, diagnósticos, medicamentos, alergias, vacunas, síntomas y crecimiento.',
        ),
        point(
          Symbols.lock,
          'Quién lo ve',
          'Solo las personas de tu núcleo a las que des acceso. Puedes ver y quitar cada acceso cuando quieras.',
        ),
        point(
          Symbols.qr_code_2,
          'Con tu médico',
          'Compartes con un enlace temporal que tú creas y que vence solo.',
        ),
        point(
          Symbols.medical_information,
          'No reemplaza a tu médico',
          'MedFile organiza tu información; las decisiones de salud son con un profesional.',
        ),
        const SizedBox(height: AppSpacing.md),
        AppButton(label: 'Empezar', expand: true, onPressed: onContinue),
      ],
    );
  }
}

/// Paso 3: la lectura con IA, opcional. Usa el mismo consentimiento de siempre.
class WelcomeAiPage extends ConsumerWidget {
  const WelcomeAiPage({super.key});

  void _finish(BuildContext context, WidgetRef ref) {
    ref.read(welcomeAiPendingProvider.notifier).set(false);
    context.go(Routes.home);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final enabled = ref.watch(aiEnabledProvider).value ?? false;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            const OnboardingStep(step: 3),
            const SizedBox(height: AppSpacing.xl),
            Semantics(header: true, child: Text('Lectura con IA (opcional)', style: text.headlineSmall)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'La IA puede leer el texto de los exámenes que tú elijas y proponer los datos para que los '
              'revises. Nada se guarda sin tu confirmación. MedFile funciona igual sin ella.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (enabled)
              const StatusChip(
                label: 'Lectura con IA activada',
                kind: StatusKind.success,
                icon: Symbols.check,
              )
            else
              AppButton(
                label: 'Ver condiciones y activar',
                variant: AppButtonVariant.secondary,
                expand: true,
                onPressed: () => toggleAi(context, ref, true),
              ),
            const SizedBox(height: AppSpacing.md),
            Text('Puedes cambiarlo cuando quieras desde el menú de tu perfil.', style: text.bodySmall),
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: enabled ? 'Ir al inicio' : 'Ahora no, ir al inicio',
              expand: true,
              onPressed: () => _finish(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}
