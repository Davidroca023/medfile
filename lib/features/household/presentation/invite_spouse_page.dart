import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/household.dart';
import 'household_providers.dart';
import 'person_form.dart';
import '../../../core/design/components/inline_error.dart';

/// Invita al cónyuge: se crea su Persona y una invitación; el servidor le envía un correo
/// con las instrucciones, y la invitación se acepta cuando inicia sesión en MedFile con ese correo.
class InviteSpousePage extends ConsumerStatefulWidget {
  const InviteSpousePage({super.key});

  @override
  ConsumerState<InviteSpousePage> createState() => _InviteSpousePageState();
}

class _InviteSpousePageState extends ConsumerState<InviteSpousePage> {
  final _email = TextEditingController();
  PersonInput? _spouse;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  bool get _valid => _email.text.contains('@') && _spouse != null;

  Future<void> _submit() async {
    final hid = ref.read(householdIdProvider).value;
    if (hid == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(householdRepositoryProvider)
          .inviteSpouse(householdId: hid, email: _email.text, spouse: _spouse!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
          'Invitación creada. Le enviamos un correo con las instrucciones para descargar MedFile '
          'y entrar con esa cuenta de Google.',
        ),
      ));
      context.pop();
    } on HouseholdException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'No se pudo crear la invitación. Revisa tu conexión e inténtalo de nuevo.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invitar a un adulto')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Invita a otro adulto que también sea acudiente del núcleo (por ejemplo, tu pareja). '
              'Cuando inicie sesión en MedFile con este correo de Google, podrá ver y gestionar la '
              'historia de los menores, y ustedes dos podrán ver la historia del otro. '
              'Cada uno puede quitar ese acceso cuando quiera.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Correo de Google del adulto invitado',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            PersonFormFields(
              nameLabel: 'Nombre completo del adulto invitado',
              onChanged: (p) => setState(() => _spouse = p),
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
                  : const Text('Crear invitación'),
            ),
          ],
        ),
      ),
    );
  }
}
