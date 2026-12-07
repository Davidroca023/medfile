import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../household/presentation/household_providers.dart';
import '../domain/clinical_record.dart';
import 'clinical_providers.dart';
import '../../../core/design/components/async_view.dart';
import '../../../core/design/components/record_tile.dart';

IconData recordIcon(RecordType t) => switch (t) {
      RecordType.allergy => Symbols.warning_amber,
      RecordType.medication => Symbols.medication,
      RecordType.condition => Symbols.assignment,
      RecordType.immunization => Symbols.vaccines,
      RecordType.familyHistory => Symbols.family_restroom,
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
        icon: const Icon(Symbols.add),
        label: Text('Agregar ${type.singular.toLowerCase()}'),
      ),
      body: AsyncView(
        value: records,
        errorMessage: 'No se pudieron cargar los registros.',
        onRetry: () => ref.invalidate(clinicalRecordsProvider((personId, type))),
        isEmpty: (list) => list.isEmpty,
        emptyMessage: 'Aún no hay registros de ${type.plural.toLowerCase()}. Pulsa "Agregar".',
        data: (list) => ListView.builder(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final r = list[i];
                  return RecordTile(
                    icon: recordIcon(type),
                    title: r.title,
                    subtitleParts: [r.subtitle],
                    hasAttachment: r.sourceDocId != null,
                    onTap: () => context.push('$base/${r.id}'),
                  );
                },
              ),
      ),
    );
  }
}
