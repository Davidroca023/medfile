import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design.dart';
import '../../clinical/domain/clinical_record.dart';
import '../../documents/presentation/file_source.dart';
import '../../growth/presentation/growth_page.dart';
import '../../household/domain/household.dart';
import '../../household/presentation/household_providers.dart';
import '../../labs/presentation/lab_form_page.dart';
import '../../symptoms/presentation/symptoms_page.dart';

/// Lo que se puede registrar con el botón + (Fase 1: nueve tipos). Cada uno abre el formulario
/// que ya existía; el + no guarda nada por su cuenta.
enum AddKind {
  document('Documento', Symbols.description),
  medication('Medicamento', Symbols.medication),
  symptom('Síntoma', Symbols.sick),
  allergy('Alergia', Symbols.allergy),
  condition('Diagnóstico', Symbols.diagnosis),
  immunization('Vacuna', Symbols.vaccines),
  lab('Laboratorio', Symbols.biotech),
  growth('Crecimiento', Symbols.straighten),
  familyHistory('Antecedente', Symbols.family_history);

  const AddKind(this.label, this.icon);
  final String label;
  final IconData icon;

  /// Tipo de registro clínico genérico, si lo es.
  RecordType? get recordType => switch (this) {
    AddKind.medication => RecordType.medication,
    AddKind.allergy => RecordType.allergy,
    AddKind.condition => RecordType.condition,
    AddKind.immunization => RecordType.immunization,
    AddKind.familyHistory => RecordType.familyHistory,
    _ => null,
  };
}

/// Abre la hoja del botón +. Si [personId] es una persona en la que puedes escribir, viene
/// elegida y se salta el paso "¿Para quién?" (se puede cambiar).
Future<void> showAddSheet(BuildContext context, {String? personId}) async {
  final choice = await showAppBottomSheet<(String, AddKind, FileSource?)>(
    context,
    builder: (_) => AddSheet(initialPersonId: personId),
  );
  if (choice == null || !context.mounted) return;
  final (pid, kind, source) = choice;
  await openAddForm(context, pid, kind, source: source);
}

/// Abre el formulario existente de [kind] para la persona [pid].
Future<void> openAddForm(BuildContext context, String pid, AddKind kind, {FileSource? source}) async {
  if (kind.recordType case final type?) {
    context.push('/persona/$pid/registros/${type.name}/nuevo');
    return;
  }
  switch (kind) {
    case AddKind.document:
      context.push('/persona/$pid/documentos/nuevo?fuente=${(source ?? FileSource.pdf).name}');
    case AddKind.symptom:
      await showNewSymptomSheet(context, pid);
    case AddKind.lab:
      await openLabForm(context, pid);
    case AddKind.growth:
      await showAddMeasurementSheet(context, pid);
    default:
      break;
  }
}

/// Contenido de la hoja +: "¿Para quién?" → "¿Qué registrar?" (→ de dónde sale el documento).
class AddSheet extends ConsumerStatefulWidget {
  const AddSheet({super.key, this.initialPersonId});

  final String? initialPersonId;

  @override
  ConsumerState<AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends ConsumerState<AddSheet> {
  String? _personId;
  bool _choosingPerson = false;
  bool _choosingSource = false;

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(householdMembersProvider).value ?? const <HouseholdMember>[];
    // Solo personas en las que puedes escribir, con su color del núcleo (posición en la lista).
    final writable = <(int, HouseholdMember, PersonSummary)>[
      for (final (i, m) in members.indexed)
        if (ref.watch(personProvider(m.personId)).value case final p? when p.canWrite) (i, m, p),
    ];
    final loading =
        ref.watch(householdMembersProvider).isLoading ||
        members.any((m) => ref.watch(personProvider(m.personId)).isLoading);

    // Persona elegida: la que llega (si puedes escribir en ella) o la única disponible.
    final chosen =
        writable.where((w) => w.$2.personId == (_personId ?? widget.initialPersonId)).firstOrNull ??
        (writable.length == 1 ? writable.single : null);

    if (writable.isEmpty) {
      return loading
          ? const SizedBox(height: 160, child: LoadingState())
          : const EmptyState(
              icon: Symbols.lock,
              title: 'No hay historias en las que puedas registrar',
              message: 'Pide a quien administra la historia que te dé permiso para agregar datos.',
            );
    }

    if (chosen == null || _choosingPerson) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text('¿Para quién?', style: Theme.of(context).textTheme.titleLarge)),
          const SizedBox(height: AppSpacing.md),
          for (final (i, m, p) in writable)
            PersonCard(
              name: p.fullName.isEmpty ? m.displayName : p.fullName,
              subtitle: p.isMe ? 'Tú' : null,
              colorIndex: i,
              selected: chosen?.$2.personId == m.personId,
              onTap: () => setState(() {
                _personId = m.personId;
                _choosingPerson = false;
              }),
            ),
        ],
      );
    }

    final (index, member, person) = chosen;
    final name = person.fullName.isEmpty ? member.displayName : person.fullName;
    final header = Row(
      children: [
        PersonAvatar(name: name, colorIndex: index),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(name, style: Theme.of(context).textTheme.titleMedium, overflow: TextOverflow.ellipsis),
        ),
        if (writable.length > 1)
          TextButton(
            onPressed: () => setState(() {
              _choosingPerson = true;
              _choosingSource = false;
            }),
            child: const Text('Cambiar', semanticsLabel: 'Cambiar de persona'),
          ),
      ],
    );

    if (_choosingSource) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: AppSpacing.md),
          Semantics(
            header: true,
            child: Text('¿De dónde sale el documento?', style: Theme.of(context).textTheme.titleLarge),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final (source, icon, label) in [
            (FileSource.camera, Symbols.photo_camera, 'Tomar foto'),
            (FileSource.gallery, Symbols.photo_library, 'Elegir de la galería'),
            (FileSource.pdf, Symbols.picture_as_pdf, 'Elegir un PDF'),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              onTap: () => Navigator.pop(context, (member.personId, AddKind.document, source)),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: AppSpacing.lg),
        Semantics(
          header: true,
          child: Text('¿Qué quieres registrar?', style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: AppSpacing.md),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          childAspectRatio: 1.05,
          children: [
            for (final kind in AddKind.values)
              _KindTile(
                kind: kind,
                onTap: () => kind == AddKind.document
                    ? setState(() => _choosingSource = true)
                    : Navigator.pop(context, (member.personId, kind, null)),
              ),
          ],
        ),
      ],
    );
  }
}

class _KindTile extends StatelessWidget {
  const _KindTile({required this.kind, required this.onTap});

  final AddKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: kind.label,
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(kind.icon, color: scheme.primary, size: 28),
                const SizedBox(height: AppSpacing.xs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(kind.label, style: Theme.of(context).textTheme.labelLarge, maxLines: 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
