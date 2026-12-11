import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../auth/presentation/auth_providers.dart';
import '../domain/household.dart';
import '../../onboarding/presentation/onboarding.dart';
import 'household_providers.dart';
import 'person_form.dart';

/// Primer ingreso: crea el núcleo familiar y la Persona del propio usuario.
class CreateHouseholdPage extends ConsumerStatefulWidget {
  const CreateHouseholdPage({super.key});

  @override
  ConsumerState<CreateHouseholdPage> createState() => _CreateHouseholdPageState();
}

class _CreateHouseholdPageState extends ConsumerState<CreateHouseholdPage> {
  final _householdName = TextEditingController();
  PersonInput? _self;
  bool _busy = false;
  bool _checkingInvites = true;
  bool _introDone = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _acceptInvitations();
  }

  /// Si alguien invitó a este correo, se acepta y el router lleva al núcleo invitado.
  Future<void> _acceptInvitations() async {
    try {
      await ref.read(householdRepositoryProvider).acceptInvitations();
    } catch (_) {
      // Sin invitaciones o sin conexión: se muestra el formulario.
    }
    if (mounted) setState(() => _checkingInvites = false);
  }

  @override
  void dispose() {
    _householdName.dispose();
    super.dispose();
  }

  bool get _valid => _householdName.text.trim().isNotEmpty && _self != null;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    // Paso 3 del primer uso: el router lo abre en cuanto el núcleo queda vinculado. Se marca antes
    // de llamar porque el vínculo puede llegar antes que la respuesta; sin núcleo no tiene efecto.
    ref.read(welcomeAiPendingProvider.notifier).set(true);
    // Tampoco se pide huella al terminar el primer uso: ya entró con Google en esta sesión (D39).
    ref.read(appLockProvider.notifier).unlockAfterOnboarding();
    try {
      await ref.read(householdRepositoryProvider)
          .createHousehold(name: _householdName.text, self: _self!);
      // El router lleva al inicio cuando el servidor vincula el núcleo a la cuenta.
    } on HouseholdException catch (e) {
      _error = e.message;
      ref.read(welcomeAiPendingProvider.notifier).set(false);
      ref.read(appLockProvider.notifier).lock();
    } catch (_) {
      _error = 'No se pudo crear el núcleo. Revisa tu conexión e inténtalo de nuevo.';
      ref.read(welcomeAiPendingProvider.notifier).set(false);
      ref.read(appLockProvider.notifier).lock();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingInvites) {
      return const Scaffold(
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Buscando invitaciones…'),
        ])),
      );
    }
    if (!_introDone) {
      return Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              tooltip: 'Cerrar sesión',
              icon: const Icon(Symbols.logout),
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
            ),
          ],
        ),
        body: SafeArea(child: WelcomeIntro(onContinue: () => setState(() => _introDone = true))),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Symbols.arrow_back),
          onPressed: () => setState(() => _introDone = false),
        ),
        title: const Text('Crea tu núcleo familiar'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Symbols.logout),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const OnboardingStep(step: 2),
            const SizedBox(height: 24),
            Text('Tu núcleo agrupa a las personas cuya historia clínica gestionas.',
                style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 24),
            AppTextField(
              label: 'Nombre del núcleo',
              hint: 'p. ej. Familia Prueba',
              required: true,
              controller: _householdName,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Semantics(header: true, child: Text('Tus datos', style: Theme.of(context).textTheme.titleMedium)),
            const SizedBox(height: 8),
            PersonFormFields(
              nameLabel: 'Tu nombre completo',
              onChanged: (p) => setState(() => _self = p),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              InlineError(_error!),
            ],
            const SizedBox(height: 24),
            AppButton(
              label: 'Crear núcleo',
              busy: _busy,
              expand: true,
              onPressed: _valid && !_busy ? _submit : null,
            ),
          ],
        ),
      ),
    );
  }
}
