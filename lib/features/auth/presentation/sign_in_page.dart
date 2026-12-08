import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/design/design.dart';

import 'auth_providers.dart';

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
                Semantics(header: true, child: Text('MedFile', style: textTheme.headlineMedium)),
                const SizedBox(height: 8),
                Text('La historia clínica de tu familia, en un solo lugar.',
                    textAlign: TextAlign.center, style: textTheme.bodyLarge),
                const SizedBox(height: 32),
                AppButton(
                  label: 'Iniciar sesión con Google',
                  icon: Symbols.login,
                  busy: _busy,
                  expand: true,
                  onPressed: _busy ? null : _signIn,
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
