import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/design/design.dart';

import 'auth_providers.dart';

/// Pantalla de bloqueo: pide huella/rostro/PIN al aparecer.
class UnlockPage extends ConsumerStatefulWidget {
  const UnlockPage({super.key});

  @override
  ConsumerState<UnlockPage> createState() => _UnlockPageState();
}

class _UnlockPageState extends ConsumerState<UnlockPage> {
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await ref.read(appLockProvider.notifier).unlock();
    if (mounted) {
      setState(() {
        _busy = false;
        _failed = !ok;
      });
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
                Icon(Symbols.lock_outline,
                    size: 72, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
                Semantics(header: true, child: Text('MedFile está bloqueado', style: textTheme.headlineSmall)),
                const SizedBox(height: 8),
                Text('Usa tu huella o el bloqueo del teléfono para continuar.',
                    textAlign: TextAlign.center, style: textTheme.bodyLarge),
                if (_failed) ...[
                  const SizedBox(height: 16),
                  const InlineError('No se pudo verificar. Inténtalo de nuevo.'),
                ],
                const SizedBox(height: 32),
                AppButton(
                  label: 'Desbloquear',
                  icon: Symbols.fingerprint,
                  busy: _busy,
                  expand: true,
                  onPressed: _busy ? null : _unlock,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
