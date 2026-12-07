import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/coming_of_age.dart';
import '../domain/household.dart';
import 'household_providers.dart';

/// Pide el correo de la persona y la invita a tomar el control de su historia (D18).
Future<void> showInviteToOwnHistoryDialog(BuildContext context, WidgetRef ref,
    {required String personId, required String name}) async {
  final email = await showDialog<String>(
    context: context,
    builder: (ctx) => _InviteDialog(name: name),
  );
  if (email == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(householdRepositoryProvider).inviteToOwnHistory(personId: personId, email: email);
    messenger.showSnackBar(SnackBar(
      content: Text('Invitación lista. Le enviamos a $email un correo con las instrucciones: debe instalar MedFile y entrar con esa cuenta de Google.'),
      duration: const Duration(seconds: 8),
    ));
  } on HouseholdException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog({required this.name});
  final String name;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Invitar a ${widget.name} a su historia'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Cuando entre con su cuenta de Google será la dueña de su historia (la misma, no una copia) '
              'y decidirá si ustedes conservan el acceso.'),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Su correo de Google', border: OutlineInputBorder()),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final v = _email.text.trim();
              if (v.contains('@')) Navigator.pop(context, v);
            },
            child: const Text('Invitar'),
          ),
        ],
      );
}

/// Aviso en la ficha de una persona que está por cumplir 18 o ya los cumplió sin entrar.
class ComingOfAgeCard extends ConsumerWidget {
  const ComingOfAgeCard({super.key, required this.person});
  final PersonSummary person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    if (person.isMe || comingOfAgeStage(person, now) == ComingOfAgeStage.none) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      color: Theme.of(context).colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.cake_outlined),
            const SizedBox(width: 8),
            Text('Mayoría de edad', style: Theme.of(context).textTheme.titleMedium),
          ]),
          const SizedBox(height: 8),
          Text(comingOfAgeMessage(person, now)),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.mail_outline),
            label: const Text('Invitar a su historia'),
            onPressed: () => showInviteToOwnHistoryDialog(context, ref,
                personId: person.personId, name: person.fullName.split(' ').first),
          ),
        ]),
      ),
    );
  }
}

/// Para la persona que acaba de tomar el control: ¿sus acudientes conservan el acceso?
class ParentsDecisionCard extends ConsumerStatefulWidget {
  const ParentsDecisionCard({super.key, required this.person});
  final PersonSummary person;

  @override
  ConsumerState<ParentsDecisionCard> createState() => _ParentsDecisionCardState();
}

class _ParentsDecisionCardState extends ConsumerState<ParentsDecisionCard> {
  bool _busy = false;

  Future<void> _decide(bool keep) async {
    if (!keep) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Quitar el acceso de tus acudientes?'),
          content: const Text('Dejarán de ver tu historia desde que cumplas 18 años (o de inmediato, si ya los '
              'cumpliste). Podrás volver a darles acceso cuando quieras.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Quitar acceso')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final minorUntil = await ref
          .read(householdRepositoryProvider)
          .setParentsAccess(personId: widget.person.personId, keep: keep);
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(keep
            ? 'Listo: tus acudientes podrán ver y agregar información, pero solo tú decides quién más accede.'
            : minorUntil == null
                ? 'Listo: tus acudientes ya no ven tu historia.'
                : 'Listo: hasta que cumplas 18 ($minorUntil) tus acudientes conservan el acceso por ley; '
                    'desde ese día ya no lo tendrán.'),
      ));
    } on HouseholdException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ahora esta historia es tuya', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('¿Quieres que tus acudientes (por ejemplo, tus papás) sigan viendo y agregando información '
                'a tu historia? Solo tú podrás decidir quién más accede, y puedes cambiarlo después.'),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(onPressed: _busy ? null : () => _decide(true), child: const Text('Sí, mantener')),
              OutlinedButton(onPressed: _busy ? null : () => _decide(false), child: const Text('No, quitar acceso')),
            ]),
          ]),
        ),
      );
}

/// Avisos de mayoría de edad en el inicio (los genera el servidor a los 90, 60, 30, 15 y 5 días y el día).
class ComingOfAgeNotices extends ConsumerWidget {
  const ComingOfAgeNotices({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(householdNoticesProvider).value ?? const [];
    final members = ref.watch(householdMembersProvider).value ?? const [];
    final today = DateTime.now();
    final items = [
      for (final n in notices.where((n) => n.type == 'coming_of_age'))
        if (members.where((m) => m.personId == n.personId).firstOrNull case final m?
            when m.role == MemberRole.dependent)
          (n, m),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final (n, m) in items)
        Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          color: Theme.of(context).colorScheme.tertiaryContainer,
          child: ListTile(
            leading: const Icon(Icons.cake_outlined),
            title: Text(_title(m.displayName.split(' ').first,
                n.adultAt.difference(DateTime(today.year, today.month, today.day)).inDays)),
            subtitle: const Text('Invítala para que tome el control de su historia.'),
            trailing: TextButton(
              onPressed: () => showInviteToOwnHistoryDialog(context, ref,
                  personId: n.personId, name: m.displayName.split(' ').first),
              child: const Text('Invitar'),
            ),
            onTap: () => context.push('/persona/${n.personId}'),
          ),
        ),
    ]);
  }

  static String _title(String name, int days) => days > 1
      ? '$name cumple 18 años en $days días'
      : days == 1
          ? '$name cumple 18 años mañana'
          : days == 0
              ? '¡$name cumple 18 años hoy!'
              : '$name ya cumplió 18 años';
}
