import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/design/components/confirm_dialog.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../export/presentation/export_pdf.dart';
import '../../identity/presentation/verify_identity_page.dart';
import '../domain/household.dart';
import 'household_providers.dart';

/// "Quién tiene acceso" a la historia de una persona, con Dar y Quitar acceso.
/// La usan la ficha anterior y la página Acceso (Fase 4.3). El servidor decide el acceso real
/// (consents → acl); aquí solo se piden los cambios por Cloud Functions.
class PersonAccessList extends ConsumerWidget {
  const PersonAccessList({super.key, required this.person, this.showTitle = true});

  final PersonSummary person;
  final bool showTitle;

  String get personId => person.personId;

  Future<void> _revoke(BuildContext context, WidgetRef ref, AccessGrant g, String who) async {
    final ok = await showConfirmDialog(
      context,
      title: '¿Quitar acceso?',
      message: '$who dejará de ver esta historia clínica de inmediato.',
      confirmLabel: 'Quitar acceso',
      destructive: true,
    );
    if (!ok) return;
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
                leading: const Icon(Symbols.person_outline),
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
                leading: const Icon(Symbols.edit_note),
                title: const Text('Ver y agregar información'),
                onTap: () => Navigator.pop(ctx, false),
              ),
              ListTile(
                leading: const Icon(Symbols.volunteer_activism),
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
    final p = person;
    final access = ref.watch(personAccessProvider(personId));
    final members = ref.watch(householdMembersProvider).value ?? const [];
    final myUid = ref.watch(authStateProvider).value?.uid;
    final nameOf = {
      for (final m in members)
        if (m.uid != null) m.uid!: m.displayName,
    };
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTitle)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Semantics(
              header: true,
              child: Text('Quién tiene acceso', style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
        if (access.isLoading && !access.hasValue)
          const ListTile(
            leading: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            subtitle: Text('Cargando accesos… Si tarda, revisa tu conexión a internet.'),
          )
        else if (access.hasError)
          ListTile(
            leading: const Icon(Symbols.error_outline),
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
            leading: const Icon(Symbols.verified_user),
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
              icon: const Icon(Symbols.person_add_alt),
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
  }
}

/// Exporta un resumen de la historia en PDF o FHIR y abre "Compartir" (Fase 5.1).
class ExportHistoryTile extends ConsumerStatefulWidget {
  const ExportHistoryTile({super.key, required this.person});
  final PersonSummary person;

  @override
  ConsumerState<ExportHistoryTile> createState() => _ExportHistoryTileState();
}

class _ExportHistoryTileState extends ConsumerState<ExportHistoryTile> {
  bool _busy = false;

  Future<void> _export() async {
    final fhir = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Symbols.picture_as_pdf),
              title: const Text('PDF (para leer)'),
              subtitle: const Text('Resumen para guardar, imprimir o enviar a una persona.'),
              onTap: () => Navigator.pop(ctx, false),
            ),
            ListTile(
              leading: const Icon(Symbols.data_object),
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
    leading: const Icon(Symbols.ios_share),
    title: const Text('Exportar historia'),
    subtitle: const Text('PDF para leer o FHIR para sistemas de salud. No incluye documentos sensibles.'),
    trailing: _busy
        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Symbols.chevron_right),
    onTap: _busy ? null : _export,
  );
}
