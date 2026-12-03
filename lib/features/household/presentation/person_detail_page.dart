import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/presentation/review_page.dart' show pendingProposalsProvider;
import '../../auth/presentation/auth_providers.dart';
import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/records_page.dart' show recordIcon;
import '../../../core/router.dart' show Routes;
import '../../export/presentation/export_pdf.dart';
import '../../identity/presentation/verify_identity_page.dart';
import '../../integrations/presentation/fhir_import_tile.dart';
import '../domain/household.dart';
import 'care_widgets.dart';
import 'coming_of_age_widgets.dart';
import 'household_providers.dart';
import 'id_document_widgets.dart';

/// Ficha de una persona: acceso a sus documentos y quién puede ver su historia.
class PersonDetailPage extends ConsumerWidget {
  const PersonDetailPage({super.key, required this.personId});

  final String personId;

  Future<void> _revoke(BuildContext context, WidgetRef ref, AccessGrant g, String who) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Quitar acceso?'),
        content: Text('$who dejará de ver esta historia clínica de inmediato.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Quitar acceso')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(householdRepositoryProvider).revokeAccess(personId: personId, consentId: g.consentId);
    } on HouseholdException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _grant(
    BuildContext context,
    WidgetRef ref,
    List<HouseholdMember> candidates, {
    bool adult = false,
  }) async {
    final chosen = await showModalBottomSheet<HouseholdMember>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('¿A quién quieres dar acceso?')),
            for (final m in candidates)
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(m.displayName),
                onTap: () => Navigator.pop(ctx, m),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !context.mounted) return;
    // Para un adulto: acceso de par (ver y editar) o como cuidador, que además comparte con el médico (D19).
    var asCaregiver = false;
    if (adult) {
      final kind = await showModalBottomSheet<bool>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(title: Text('¿Qué acceso le das a ${chosen.displayName}?')),
              ListTile(
                leading: const Icon(Icons.edit_note),
                title: const Text('Ver y agregar información'),
                onTap: () => Navigator.pop(ctx, false),
              ),
              ListTile(
                leading: const Icon(Icons.volunteer_activism_outlined),
                title: const Text('Cuidador'),
                subtitle: const Text('Además puede compartir tu historia con el médico'),
                onTap: () => Navigator.pop(ctx, true),
              ),
            ],
          ),
        ),
      );
      if (kind == null) return;
      asCaregiver = kind;
    }
    try {
      await ref
          .read(householdRepositoryProvider)
          .grantAccess(personId: personId, granteeUid: chosen.uid!, asCaregiver: asCaregiver);
    } on HouseholdException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId));
    final access = ref.watch(personAccessProvider(personId));
    final members = ref.watch(householdMembersProvider).value ?? const [];
    final myUid = ref.watch(authStateProvider).value?.uid;
    final nameOf = {
      for (final m in members)
        if (m.uid != null) m.uid!: m.displayName,
    };

    return Scaffold(
      appBar: AppBar(title: Text(person.value?.fullName ?? 'Persona')),
      body: person.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('No se pudo cargar la persona.')),
        data: (p) {
          if (p == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No tienes acceso a la historia clínica de esta persona.', textAlign: TextAlign.center),
              ),
            );
          }
          final grants = access.value ?? const <AccessGrant>[];
          final withAccess = {for (final g in grants) g.granteeUid};
          // Adultos activos del núcleo que hoy no tienen acceso (para "Dar acceso").
          final candidates = [
            for (final m in members)
              if (m.uid != null &&
                  !m.invited &&
                  m.role != MemberRole.dependent &&
                  m.uid != myUid &&
                  !withAccess.contains(m.uid))
                m,
          ];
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
                  leading: const Icon(Icons.auto_awesome),
                  title: Text('Por revisar (${ref.watch(pendingProposalsProvider(personId)).value!.length})'),
                  subtitle: const Text('Datos de la IA o de un archivo importado que esperan tu confirmación'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/persona/$personId/por-revisar'),
                ),
              if (p.canShare)
                ListTile(
                  leading: const Icon(Icons.qr_code_2),
                  title: const Text('Compartir con el médico'),
                  subtitle: const Text('Enlace o QR temporal, sin cuenta'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/persona/$personId/compartir'),
                ),
              if (p.canShare)
                ListTile(
                  leading: const Icon(Icons.computer),
                  title: const Text('Software del consultorio'),
                  subtitle: const Text('Conectar su sistema, accesos y quién vio la historia'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/persona/$personId/software'),
                ),
              if (p.canShare) _ExportTile(person: p),
              if (p.canManage || p.isCaregiver) FhirImportTile(person: p),
              ListTile(
                leading: const Icon(Icons.timeline),
                title: const Text('Línea de tiempo'),
                subtitle: const Text('Todo, ordenado por fecha'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/persona/$personId/linea-de-tiempo'),
              ),
              ListTile(
                leading: const Icon(Icons.folder_open),
                title: const Text('Documentos'),
                subtitle: const Text('Exámenes, imágenes, fórmulas y más'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/persona/$personId/documentos'),
              ),
              ListTile(
                leading: const Icon(Icons.show_chart),
                title: const Text('Crecimiento'),
                subtitle: const Text('Peso, talla y curvas de la OMS'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/persona/$personId/crecimiento'),
              ),
              ListTile(
                leading: const Icon(Icons.biotech),
                title: const Text('Laboratorio'),
                subtitle: const Text('Resultados confirmados y su evolución'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/persona/$personId/laboratorio'),
              ),
              ListTile(
                leading: const Icon(Icons.family_restroom),
                title: const Text('Familia y antecedentes'),
                subtitle: const Text('Parentesco y enfermedades en la familia'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/persona/$personId/familia'),
              ),
              ListTile(
                leading: const Icon(Icons.sick_outlined),
                title: const Text('Síntomas'),
                subtitle: const Text('Con nota de voz opcional'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/persona/$personId/sintomas'),
              ),
              for (final t in RecordType.values.where((t) => t != RecordType.familyHistory))
                ListTile(
                  leading: Icon(recordIcon(t)),
                  title: Text(t.plural),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/persona/$personId/registros/${t.name}'),
                ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text('Quién tiene acceso', style: Theme.of(context).textTheme.titleMedium),
              ),
              if (access.isLoading && !access.hasValue)
                const ListTile(
                  leading: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  subtitle: Text('Cargando accesos… Si tarda, revisa tu conexión a internet.'),
                )
              else if (access.hasError)
                ListTile(
                  leading: const Icon(Icons.error_outline),
                  // Solo el código técnico del error, sin datos de la persona.
                  subtitle: Text(
                    'No se pudo cargar la lista de accesos '
                    '(código: ${access.error is FirebaseException ? (access.error as FirebaseException).code : access.error.runtimeType}).',
                  ),
                )
              else if (grants.isEmpty)
                const ListTile(subtitle: Text('No hay accesos activos registrados para esta persona.')),
              for (final g in grants)
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Row(
                    children: [
                      Flexible(child: Text(g.granteeUid == myUid ? 'Tú' : (nameOf[g.granteeUid] ?? 'Otra cuenta'))),
                      if (g.verificationLevel >= 2) ...[const SizedBox(width: 6), const VerifiedBadge()],
                    ],
                  ),
                  subtitle: Text(
                    [
                      g.roleLabel,
                      if (g.verificationLevel >= 2) 'identidad verificada',
                      if (g.validUntil != null)
                        'hasta ${g.validUntil!.day}/${g.validUntil!.month}/${g.validUntil!.year}',
                    ].join(' · '),
                  ),
                  // Quita accesos quien administra la historia; cualquiera puede renunciar al suyo.
                  trailing: g.revocable && (p.canManage || g.granteeUid == myUid)
                      ? TextButton(
                          onPressed: () => _revoke(
                            context,
                            ref,
                            g,
                            g.granteeUid == myUid ? 'Tú' : (nameOf[g.granteeUid] ?? 'Esa cuenta'),
                          ),
                          child: const Text('Quitar'),
                        )
                      : null,
                ),
              if (p.canManage && access.hasValue && candidates.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: OutlinedButton.icon(
                    onPressed: () => _grant(context, ref, candidates, adult: p.lifecycle == 'independent'),
                    icon: const Icon(Icons.person_add_alt),
                    label: const Text('Dar acceso a otro adulto del núcleo'),
                  ),
                ),
              if (!p.canManage)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Solo el dueño de esta historia puede dar o quitar accesos a otras personas.'),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Exporta un resumen de la historia en PDF y abre "Compartir" (Fase 5.1).
class _ExportTile extends ConsumerStatefulWidget {
  const _ExportTile({required this.person});
  final PersonSummary person;

  @override
  ConsumerState<_ExportTile> createState() => _ExportTileState();
}

class _ExportTileState extends ConsumerState<_ExportTile> {
  bool _busy = false;

  Future<void> _export() async {
    final fhir = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('PDF (para leer)'),
              subtitle: const Text('Resumen para guardar, imprimir o enviar a una persona.'),
              onTap: () => Navigator.pop(ctx, false),
            ),
            ListTile(
              leading: const Icon(Icons.data_object),
              title: const Text('FHIR (para sistemas de salud)'),
              subtitle: const Text('Archivo estándar que una clínica o un software médico puede importar.'),
              onTap: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      ),
    );
    if (fhir == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await (fhir ? exportAndShareFhir(ref, widget.person) : exportAndShareHistory(ref, widget.person));
    } catch (e) {
      // Solo el tipo de error, nunca datos médicos (invariante 4).
      debugPrint('Exportar historia falló: ${e.runtimeType}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo generar el archivo (${e.runtimeType}). Inténtalo de nuevo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.ios_share),
    title: const Text('Exportar historia'),
    subtitle: const Text('PDF para leer o FHIR para sistemas de salud. No incluye documentos sensibles.'),
    trailing: _busy
        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.chevron_right),
    onTap: _busy ? null : _export,
  );
}
