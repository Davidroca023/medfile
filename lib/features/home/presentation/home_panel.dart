import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_info.dart';
import '../../../core/design/design.dart';
import '../../../core/flavor.dart';
import '../../../core/router.dart';
import '../../ai/presentation/review_page.dart';
import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/clinical_providers.dart';
import '../../export/domain/history_report.dart' show ageLabel;
import '../../household/domain/household.dart';
import '../../household/presentation/care_widgets.dart';
import '../../household/presentation/coming_of_age_widgets.dart';
import '../../household/presentation/household_providers.dart';
import '../../household/presentation/invitation_widgets.dart';
import '../../identity/presentation/identity_providers.dart';
import '../../notifications/push_service.dart';
import '../../shell/presentation/profile_menu.dart';

/// Inicio como panel (Fase 4.2): una tarjeta por persona con lo urgente. Solo usa datos que la
/// app ya guarda y lo que cada cuenta puede leer; una historia sin acceso muestra solo el nombre.
class HomePanel extends ConsumerWidget {
  const HomePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(appInfoProvider);
    final members = ref.watch(householdMembersProvider);
    final invitations = ref.watch(pendingInvitationsProvider).value ?? const {};
    ref.watch(pushRegistrationProvider); // registra este teléfono para avisos (D20)
    final myPid = ref.watch(myPersonIdProvider);
    final myName = (members.value ?? const <HouseholdMember>[])
        .where((m) => m.personId == myPid)
        .firstOrNull
        ?.displayName
        .split(' ')
        .first;

    return Scaffold(
      appBar: AppBar(
        title: Text(info.flavor.appTitle),
        actions: const [
          ProfileMenuButton(),
          SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: AsyncView<List<HouseholdMember>>(
        value: members,
        errorMessage: 'No se pudo cargar el núcleo familiar.',
        onRetry: () => ref.invalidate(householdMembersProvider),
        data: (list) => ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.screen, AppSpacing.sm, AppSpacing.screen, 0),
              child: Semantics(
                header: true,
                child: Text(
                  myName == null || myName.isEmpty ? 'Hola' : 'Hola, $myName',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
              child: Text(
                'Esto es lo que pide atención en tu familia.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
            // Avisos legales de siempre: mayoría de edad (D18) y cuidado (D19).
            const ComingOfAgeNotices(),
            const CareNotices(),
            SectionHeader(
              title: 'Tu familia',
              actionLabel: 'Agregar',
              onAction: () => showAddPersonSheet(context),
            ),
            for (final (i, m) in list.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
                child: PersonPanelCard(member: m, colorIndex: i, invitation: invitations[m.personId]),
              ),
            if (info.flavor == Flavor.dev)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.screen),
                child: Text(
                  'Ambiente: ${info.flavor.name} · Firebase: ${info.firebaseProjectId}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Las tres formas de agregar a alguien (las mismas de antes).
Future<void> showAddPersonSheet(BuildContext context) => showAppBottomSheet<void>(
  context,
  title: 'Agregar a alguien',
  builder: (ctx) => Column(
    children: [
      for (final (icon, title, subtitle, route) in [
        (Symbols.child_care, 'Un menor', 'Un hijo o hija a tu cargo', Routes.addPerson),
        (
          Symbols.elderly,
          'Un adulto a cargo',
          'Por ejemplo, un abuelo que acompañas con su salud',
          Routes.addCaredAdult,
        ),
        (
          Symbols.favorite,
          'Otro adulto acudiente',
          'Por ejemplo, tu pareja. Le llega un correo para unirse',
          Routes.inviteSpouse,
        ),
      ])
        ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          onTap: () {
            Navigator.pop(ctx);
            context.push(route);
          },
        ),
    ],
  ),
);

String roleLabel(HouseholdMember m) => switch (m.role) {
  MemberRole.guardian => 'Acudiente',
  MemberRole.adult => 'Adulto',
  MemberRole.dependent => 'Menor a cargo',
  MemberRole.cared => 'Adulto a cargo',
};

/// Lo urgente de una persona, en el orden en que pide atención.
List<StatusChip> urgentChips({
  required PersonSummary? person,
  required HouseholdMember member,
  int pendingReview = 0,
  int activeMedications = 0,
  List<String> severeAllergies = const [],
}) => [
  if (member.invited) const StatusChip(label: 'Invitación pendiente', kind: StatusKind.warning),
  for (final a in severeAllergies)
    StatusChip(label: 'Alergia grave: $a', kind: StatusKind.error, icon: Symbols.warning),
  if (person?.parentsDecision == 'pending')
    const StatusChip(label: 'Decidir acceso a los 18', kind: StatusKind.warning, icon: Symbols.cake),
  if (person?.careStatus == 'evidence_pending')
    const StatusChip(label: 'Falta el respaldo del cuidado', kind: StatusKind.warning),
  if (person?.careStatus == 'review_overdue')
    const StatusChip(label: 'Revisión del cuidado vencida', kind: StatusKind.error),
  if (pendingReview > 0)
    StatusChip(
      label: pendingReview == 1 ? '1 por revisar' : '$pendingReview por revisar',
      kind: StatusKind.info,
      icon: Symbols.fact_check,
    ),
  if (activeMedications > 0)
    StatusChip(
      label: activeMedications == 1 ? '1 medicamento activo' : '$activeMedications medicamentos activos',
      icon: Symbols.medication,
    ),
];

/// Tarjeta de una persona en Inicio: al tocarla se abre su vista de Salud.
class PersonPanelCard extends ConsumerWidget {
  const PersonPanelCard({super.key, required this.member, required this.colorIndex, this.invitation});

  final HouseholdMember member;
  final int colorIndex;
  final HouseholdInvitation? invitation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pid = member.personId;
    final person = ref.watch(personProvider(pid)).value;
    // Solo se consulta lo que esta cuenta puede leer.
    final readable = person != null;
    final pending = readable ? (ref.watch(pendingProposalsProvider(pid)).value?.length ?? 0) : 0;
    final meds = readable
        ? (ref.watch(clinicalRecordsProvider((pid, RecordType.medication))).value ?? const <ClinicalRecord>[])
        : const <ClinicalRecord>[];
    final allergies = readable
        ? (ref.watch(clinicalRecordsProvider((pid, RecordType.allergy))).value ?? const <ClinicalRecord>[])
        : const <ClinicalRecord>[];

    final birth = DateTime.tryParse(person?.birthDate ?? '');
    final subtitle = [
      if (birth != null) ageLabel(birth, DateTime.now()),
      roleLabel(member),
      if (!readable && !member.invited) 'solo ves su nombre',
    ].join(' · ');

    final chips = urgentChips(
      person: person,
      member: member,
      pendingReview: pending,
      activeMedications: meds.where((m) => m.values['active'] == true).length,
      severeAllergies: [
        for (final a in allergies)
          if (a.values['severity'] == 'severe') a.title,
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PersonCard(
          name: person?.fullName.isNotEmpty == true ? person!.fullName : member.displayName,
          subtitle: subtitle,
          colorIndex: colorIndex,
          tags: chips,
          trailing: person?.canShare == true
              ? IconButton(
                  tooltip: 'Compartir con el médico',
                  icon: const Icon(Symbols.qr_code_2),
                  onPressed: () => context.push('/persona/$pid/compartir'),
                )
              : const Icon(Symbols.chevron_right),
          onTap: () => context.push(Routes.person(pid)),
        ),
        // Correo de invitación (Fase 2.1), con Reenviar.
        if (invitation case final inv?)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.lg, bottom: AppSpacing.sm),
            child: InvitationEmailStatus(invitation: inv),
          ),
      ],
    );
  }
}
