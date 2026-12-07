import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/clinical_providers.dart';
import '../data/firebase_kinship_repository.dart';
import '../domain/household.dart';
import '../domain/kinship.dart';
import 'household_providers.dart';

final kinshipRepositoryProvider = Provider((ref) => FirebaseKinshipRepository());

final kinshipProvider = StreamProvider.autoDispose.family<List<KinshipLink>, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  return ref.watch(kinshipRepositoryProvider).watch(personId);
});

/// Parentesco dentro del núcleo y antecedentes de parientes sin perfil (Fase 2.5).
class FamilyPage extends ConsumerWidget {
  const FamilyPage({super.key, required this.personId});
  final String personId;

  Future<void> _add(BuildContext context, WidgetRef ref, PersonSummary person, List<HouseholdMember> others) async {
    final result = await showModalBottomSheet<KinshipLink>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LinkSheet(person: person, others: others),
    );
    if (result == null) return;
    try {
      final both = await ref.read(kinshipRepositoryProvider)
          .link(personId: personId, sexOfPerson: person.sexAtBirth, link: result);
      if (!both && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Guardado aquí. No tienes permiso para anotarlo también en la otra persona.'),
        ));
      }
    } on FirebaseException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No tienes permiso para editar la familia de esta persona.')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId)).value;
    final links = ref.watch(kinshipProvider(personId)).value ?? const [];
    final members = ref.watch(householdMembersProvider).value ?? const [];
    final history = ref.watch(clinicalRecordsProvider((personId, RecordType.familyHistory))).value ?? const [];
    final nameOf = {for (final m in members) m.personId: m.displayName};
    final others = members.where((m) => m.personId != personId && !m.invited).toList();

    return Scaffold(
      appBar: AppBar(title: Text('Familia${person == null ? '' : ' · ${person.fullName}'}')),
      body: person == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text('Parentesco en el núcleo', style: Theme.of(context).textTheme.titleMedium),
                ),
                if (links.isEmpty)
                  const ListTile(subtitle: Text('Aún no hay relaciones registradas.')),
                for (final l in links)
                  ListTile(
                    leading: const Icon(Symbols.people_outline),
                    title: Text(nameOf[l.personId] ?? 'Persona del núcleo'),
                    subtitle: Text('${l.relation.label}${l.biological ? ' · biológico' : ''}'),
                    trailing: IconButton(
                      tooltip: 'Quitar relación',
                      icon: const Icon(Symbols.link_off),
                      onPressed: () => ref.read(kinshipRepositoryProvider).unlink(personId: personId, otherId: l.personId),
                    ),
                  ),
                if (others.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: OutlinedButton.icon(
                      onPressed: () => _add(context, ref, person, others),
                      icon: const Icon(Symbols.add_link),
                      label: const Text('Agregar relación'),
                    ),
                  ),
                const Divider(height: 32),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text('Antecedentes familiares', style: Theme.of(context).textTheme.titleMedium),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text('Enfermedades de parientes que no están en MedFile (abuelos, tíos…).'),
                ),
                for (final r in history)
                  ListTile(
                    leading: const Icon(Symbols.family_restroom),
                    title: Text(r.title),
                    subtitle: Text(r.subtitle),
                    onTap: () => context.push('/persona/$personId/registros/familyHistory/${r.id}'),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/persona/$personId/registros/familyHistory/nuevo'),
                    icon: const Icon(Symbols.add),
                    label: const Text('Agregar antecedente'),
                  ),
                ),
              ],
            ),
    );
  }
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.person, required this.others});
  final PersonSummary person;
  final List<HouseholdMember> others;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  String? _other;
  Relation? _relation;
  bool _biological = true;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Agregar relación', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _other,
            decoration: const InputDecoration(labelText: 'Persona', border: OutlineInputBorder()),
            items: [for (final m in widget.others) DropdownMenuItem(value: m.personId, child: Text(m.displayName))],
            onChanged: (v) => setState(() => _other = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Relation>(
            initialValue: _relation,
            decoration: InputDecoration(
              labelText: 'Es ___ de ${widget.person.fullName}',
              border: const OutlineInputBorder(),
            ),
            items: [for (final r in Relation.values) DropdownMenuItem(value: r, child: Text(r.label))],
            onChanged: (v) => setState(() {
              _relation = v;
              if (v != null) _biological = v.defaultBiological;
            }),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Parentesco biológico'),
            subtitle: const Text('Cuenta para antecedentes hereditarios'),
            value: _biological,
            onChanged: (v) => setState(() => _biological = v),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _other == null || _relation == null
                ? null
                : () => Navigator.pop(
                      context,
                      KinshipLink(personId: _other!, relation: _relation!, biological: _biological),
                    ),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}
