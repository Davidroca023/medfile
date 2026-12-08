import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../ai/presentation/review_page.dart' show pendingProposalsProvider;
import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/records_page.dart' show recordIcon;
import '../../../core/router.dart' show Routes;
import '../../identity/presentation/verify_identity_page.dart';
import '../../integrations/presentation/fhir_import_tile.dart';
import 'access_widgets.dart';
import 'care_widgets.dart';
import 'coming_of_age_widgets.dart';
import 'household_providers.dart';
import 'id_document_widgets.dart';
import '../../../core/design/components/async_view.dart';

/// Ficha de una persona: acceso a sus documentos y quién puede ver su historia.
class PersonDetailPage extends ConsumerWidget {
  const PersonDetailPage({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId));

    return Scaffold(
      appBar: AppBar(title: Text(person.value?.fullName ?? 'Persona')),
      body: AsyncView(
        value: person,
        errorMessage: 'No se pudo cargar la persona.',
        onRetry: () => ref.invalidate(personProvider(personId)),
        data: (p) {
          if (p == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No tienes acceso a la historia clínica de esta persona.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(
            children: [
              ListTile(
                title: Text(p.fullName, style: Theme.of(context).textTheme.titleLarge),
                subtitle: Text('Fecha de nacimiento: ${p.birthDate}'),
              ),
              IdDocumentTile(person: p),
              if (p.isMe) MyIdentityTile(onOpen: () => context.push(Routes.verifyIdentity)),
              CaregiverVerifyHint(person: p, onOpen: () => context.push(Routes.verifyIdentity)),
              ComingOfAgeCard(person: p),
              CareCard(person: p),
              CareSummaryTile(person: p),
              if (p.isMe && p.parentsDecision == 'pending') ParentsDecisionCard(person: p),
              if ((ref.watch(pendingProposalsProvider(personId)).value ?? const []).isNotEmpty)
                ListTile(
                  leading: const Icon(Symbols.auto_awesome),
                  title: Text('Por revisar (${ref.watch(pendingProposalsProvider(personId)).value!.length})'),
                  subtitle: const Text(
                    'Datos de la IA o de un archivo importado que esperan tu confirmación',
                  ),
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => context.push('/persona/$personId/por-revisar'),
                ),
              if (p.canShare)
                ListTile(
                  leading: const Icon(Symbols.qr_code_2),
                  title: const Text('Compartir con el médico'),
                  subtitle: const Text('Enlace o QR temporal, sin cuenta'),
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => context.push('/persona/$personId/compartir'),
                ),
              if (p.canShare)
                ListTile(
                  leading: const Icon(Symbols.computer),
                  title: const Text('Software del consultorio'),
                  subtitle: const Text('Conectar su sistema, accesos y quién vio la historia'),
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => context.push('/persona/$personId/software'),
                ),
              if (p.canShare) ExportHistoryTile(person: p),
              if (p.canManage || p.isCaregiver) FhirImportTile(person: p),
              ListTile(
                leading: const Icon(Symbols.timeline),
                title: const Text('Línea de tiempo'),
                subtitle: const Text('Todo, ordenado por fecha'),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push('/persona/$personId/linea-de-tiempo'),
              ),
              ListTile(
                leading: const Icon(Symbols.folder_open),
                title: const Text('Documentos'),
                subtitle: const Text('Exámenes, imágenes, fórmulas y más'),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push('/persona/$personId/documentos'),
              ),
              ListTile(
                leading: const Icon(Symbols.show_chart),
                title: const Text('Crecimiento'),
                subtitle: const Text('Peso, talla y curvas de la OMS'),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push('/persona/$personId/crecimiento'),
              ),
              ListTile(
                leading: const Icon(Symbols.biotech),
                title: const Text('Laboratorio'),
                subtitle: const Text('Resultados confirmados y su evolución'),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push('/persona/$personId/laboratorio'),
              ),
              ListTile(
                leading: const Icon(Symbols.family_restroom),
                title: const Text('Familia y antecedentes'),
                subtitle: const Text('Parentesco y enfermedades en la familia'),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push('/persona/$personId/familia'),
              ),
              ListTile(
                leading: const Icon(Symbols.sick),
                title: const Text('Síntomas'),
                subtitle: const Text('Con nota de voz opcional'),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push('/persona/$personId/sintomas'),
              ),
              for (final t in RecordType.values.where((t) => t != RecordType.familyHistory))
                ListTile(
                  leading: Icon(recordIcon(t)),
                  title: Text(t.plural),
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => context.push('/persona/$personId/registros/${t.name}'),
                ),
              const Divider(),
              PersonAccessList(person: p),
            ],
          );
        },
      ),
    );
  }
}
