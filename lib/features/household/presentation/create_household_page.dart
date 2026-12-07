import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../auth/presentation/auth_providers.dart';
import '../domain/household.dart';
import 'household_providers.dart';
import 'person_form.dart';
import '../../../core/design/components/inline_error.dart';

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
    try {
      await ref.read(householdRepositoryProvider)
          .createHousehold(name: _householdName.text, self: _self!);
      // El router lleva al inicio cuando el servidor vincula el núcleo a la cuenta.
    } on HouseholdException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'No se pudo crear el núcleo. Revisa tu conexión e inténtalo de nuevo.';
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
    return Scaffold(
      appBar: AppBar(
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
            Text('Tu núcleo agrupa a las personas cuya historia clínica gestionas.',
                style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 24),
            TextField(
              controller: _householdName,
              decoration: const InputDecoration(
                labelText: 'Nombre del núcleo (p. ej. Familia Prueba)',
                border: OutlineInputBorder(),
              ),
              maxLength: 80,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Text('Tus datos', style: Theme.of(context).textTheme.titleMedium),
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
            FilledButton(
              onPressed: _valid && !_busy ? _submit : null,
              child: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Crear núcleo'),
            ),
          ],
        ),
      ),
    );
  }
}
