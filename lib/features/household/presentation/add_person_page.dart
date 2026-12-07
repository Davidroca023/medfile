import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/household.dart';
import 'household_providers.dart';
import 'person_form.dart';
import '../../../core/design/components/inline_error.dart';

/// Agrega un menor al núcleo (los adultos se invitan, paso 1.2c).
class AddPersonPage extends ConsumerStatefulWidget {
  const AddPersonPage({super.key});

  @override
  ConsumerState<AddPersonPage> createState() => _AddPersonPageState();
}

class _AddPersonPageState extends ConsumerState<AddPersonPage> {
  PersonInput? _person;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    final hid = ref.read(householdIdProvider).value;
    if (hid == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(householdRepositoryProvider).addDependent(householdId: hid, person: _person!);
      if (mounted) context.pop();
    } on HouseholdException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'No se pudo agregar la persona. Revisa tu conexión e inténtalo de nuevo.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Agregar persona')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Agrega a un menor de edad del núcleo. Tendrás acceso como acudiente hasta que cumpla 18 años.',
                style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 24),
            PersonFormFields(
              nameLabel: 'Nombre completo',
              onChanged: (p) => setState(() => _person = p),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              InlineError(_error!),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _person != null && !_busy ? _submit : null,
              child: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Agregar'),
            ),
          ],
        ),
      ),
    );
  }
}
