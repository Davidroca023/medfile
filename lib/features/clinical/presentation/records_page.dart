import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../household/presentation/household_providers.dart';
import '../domain/clinical_record.dart';
import 'clinical_providers.dart';

IconData recordIcon(RecordType t) => switch (t) {
      RecordType.allergy => Icons.warning_amber_outlined,
      RecordType.medication => Icons.medication_outlined,
      RecordType.condition => Icons.assignment_outlined,
      RecordType.immunization => Icons.vaccines_outlined,
      RecordType.familyHistory => Icons.family_restroom,
    };

/// Lista de un tipo de registro (p. ej. alergias) de una persona.
class RecordsPage extends ConsumerWidget {
  const RecordsPage({super.key, required this.personId, required this.type});

  final String personId;
  final RecordType type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId)).value;
    final records = ref.watch(clinicalRecordsProvider((personId, type)));
    final base = '/persona/$personId/registros/${type.name}';

    return Scaffold(
      appBar: AppBar(title: Text('${type.plural}${person == null ? '' : ' · ${person.fullName}'}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('$base/nuevo'),
        icon: const Icon(Icons.add),
        label: Text('Agregar ${type.singular.toLowerCase()}'),
      ),
      body: records.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('No se pudieron cargar los registros.')),
        data: (list) => list.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Aún no hay registros de ${type.plural.toLowerCase()}. Pulsa "Agregar".',
                      textAlign: TextAlign.center),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final r = list[i];
                  return ListTile(
                    leading: Icon(recordIcon(type)),
                    title: Text(r.title),
                    subtitle: r.subtitle.isEmpty ? null : Text(r.subtitle),
                    trailing: r.sourceDocId != null ? const Icon(Icons.attach_file, size: 18) : null,
                    onTap: () => context.push('$base/${r.id}'),
                  );
                },
              ),
      ),
    );
  }
}
