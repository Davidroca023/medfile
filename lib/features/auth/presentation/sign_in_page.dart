import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'auth_providers.dart';
import '../../../core/design/components/inline_error.dart';

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key});

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  bool _busy = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } catch (_) {
      // Sin detalles en pantalla ni en logs: solo un mensaje genérico.
      _error = 'No se pudo iniciar sesión. Revisa tu conexión e inténtalo de nuevo.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.folder_shared,
                    size: 72, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
                Text('MedFile', style: textTheme.headlineMedium),
                const SizedBox(height: 8),
                Text('La historia clínica de tu familia, en un solo lugar.',
                    textAlign: TextAlign.center, style: textTheme.bodyLarge),
                const SizedBox(height: 32),
                FilledButton.icon(
                  onPressed: _busy ? null : _signIn,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Symbols.login),
                  label: const Text('Iniciar sesión con Google'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  InlineError(_error!, textAlign: TextAlign.center),
                ],
                const SizedBox(height: 32),
                Text('MedFile no reemplaza a un médico.',
                    style: textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
