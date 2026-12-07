import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../domain/household.dart';
import 'household_providers.dart';

/// Estado del correo de una invitación pendiente y botón "Reenviar" (Fase 2.1).
class InvitationEmailStatus extends ConsumerStatefulWidget {
  const InvitationEmailStatus({super.key, required this.invitation, this.now});

  final HouseholdInvitation invitation;

  /// Solo para pruebas.
  final DateTime? now;

  @override
  ConsumerState<InvitationEmailStatus> createState() => _InvitationEmailStatusState();
}

class _InvitationEmailStatusState extends ConsumerState<InvitationEmailStatus> {
  bool _busy = false;

  Future<void> _resend() async {
    final hid = ref.read(householdIdProvider).value;
    if (hid == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final sent = await ref
          .read(householdRepositoryProvider)
          .resendInvitation(householdId: hid, invitationId: widget.invitation.id);
      messenger.showSnackBar(SnackBar(
        content: Text(sent ? 'Le enviamos el correo de nuevo.' : 'No se pudo enviar el correo. Inténtalo más tarde.'),
      ));
    } on HouseholdException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('No se pudo reenviar. Revisa tu conexión.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(householdIdProvider); // lo mantiene vivo para el reenvío
    final now = widget.now ?? DateTime.now();
    final state = widget.invitation.emailState(now);
    final scheme = Theme.of(context).colorScheme;
    final color = switch (state) {
      InvitationEmailState.failed || InvitationEmailState.expired => scheme.error,
      _ => scheme.onSurfaceVariant,
    };
    return Row(
      children: [
        Icon(
          switch (state) {
            InvitationEmailState.sent => Symbols.mark_email_read,
            InvitationEmailState.failed => Symbols.error_outline,
            InvitationEmailState.expired => Symbols.timer_off,
            InvitationEmailState.sending => Symbols.schedule_send,
          },
          size: 16,
          color: color,
        ),
        const SizedBox(width: 6),
        Flexible(child: Text(state.label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color))),
        // También en 'enviando': una invitación creada antes de activar el correo nunca tendrá estado.
        if (widget.invitation.canResend(now))
          TextButton(
            onPressed: _busy ? null : _resend,
            child: _busy
                ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Reenviar'),
          ),
      ],
    );
  }
}
