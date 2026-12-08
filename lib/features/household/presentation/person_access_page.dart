import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import '../../../core/router.dart' show Routes;
import '../../identity/presentation/verify_identity_page.dart';
import '../../integrations/presentation/fhir_import_tile.dart';
import 'access_widgets.dart';
import 'care_widgets.dart';
import 'household_providers.dart';
import 'id_document_widgets.dart';

/// Acceso (Fase 4.3): todo lo que decide quién ve la historia de una persona y cómo sale de la app.
/// Reúne lo que antes estaba al final de la ficha; los permisos son los mismos.
class PersonAccessPage extends ConsumerWidget {
  const PersonAccessPage({super.key, required this.personId});

  static String route(String personId) => '/persona/$personId/acceso';

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId));
    return Scaffold(
      appBar: AppBar(title: Text('Acceso${person.value == null ? '' : ' · ${person.value!.fullName}'}')),
      body: AsyncView(
        value: person,
        errorMessage: 'No se pudo cargar la persona.',
        onRetry: () => ref.invalidate(personProvider(personId)),
        data: (p) {
          if (p == null) {
            return const EmptyState(
              icon: Symbols.lock,
              title: 'Sin acceso',
              message: 'No tienes acceso a la historia clínica de esta persona.',
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
            children: [
              const SectionHeader(title: 'Quién tiene acceso'),
              PersonAccessList(person: p, showTitle: false),
              if (p.canShare) ...[
                const SectionHeader(title: 'Compartir con profesionales'),
                ListTile(
                  leading: const Icon(Symbols.qr_code_2),
                  title: const Text('Compartir con el médico'),
                  subtitle: const Text('Enlace o QR temporal, sin cuenta'),
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => context.push('/persona/$personId/compartir'),
                ),
                ListTile(
                  leading: const Icon(Symbols.computer),
                  title: const Text('Software del consultorio'),
                  subtitle: const Text('Conectar su sistema, accesos y quién vio la historia'),
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => context.push('/persona/$personId/software'),
                ),
              ],
              if (p.canShare || p.canManage || p.isCaregiver) ...[
                const SectionHeader(title: 'Exportar e importar'),
                if (p.canShare) ExportHistoryTile(person: p),
                if (p.canManage || p.isCaregiver) FhirImportTile(person: p),
              ],
              const SectionHeader(title: 'Datos de la persona'),
              IdDocumentTile(person: p),
              if (p.isMe) MyIdentityTile(onOpen: () => context.push(Routes.verifyIdentity)),
              CareSummaryTile(person: p),
            ],
          );
        },
      ),
    );
  }
}
