import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'design.dart';

/// Galería del sistema de diseño (Fase 3). Solo existe en la compilación dev: la ruta y la
/// opción del menú no se registran en prod. Sirve para revisar cada componente en claro,
/// oscuro y con texto grande sin buscar la pantalla donde aparece. Usa datos ficticios.
class DesignGalleryPage extends StatefulWidget {
  const DesignGalleryPage({super.key});

  static const route = '/dev/galeria';

  @override
  State<DesignGalleryPage> createState() => _DesignGalleryPageState();
}

class _DesignGalleryPageState extends State<DesignGalleryPage> {
  ThemeMode _mode = ThemeMode.system;
  double _textScale = 1;
  bool _busy = false;
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final platformDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final dark = _mode == ThemeMode.dark || (_mode == ThemeMode.system && platformDark);
    return Theme(
      data: dark ? AppTheme.dark : AppTheme.light,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(_textScale)),
        child: Builder(builder: (context) => _scaffold(context)),
      ),
    );
  }

  Widget _scaffold(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final status = AppStatusColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Galería de diseño')),
      bottomNavigationBar: AppNavigationBar(
        selectedIndex: _tab,
        onSelected: (i) => setState(() => _tab = i),
        onAdd: () => _openSheet(context),
        destinations: const [
          AppNavDestination(icon: Symbols.home, selectedIcon: Symbols.home, label: 'Inicio'),
          AppNavDestination(icon: Symbols.favorite, selectedIcon: Symbols.favorite, label: 'Salud'),
          AppNavDestination(icon: Symbols.folder, selectedIcon: Symbols.folder, label: 'Documentos'),
          AppNavDestination(
            icon: Symbols.fact_check,
            selectedIcon: Symbols.fact_check,
            label: 'Por revisar',
            badgeCount: 3,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          // Controles de vista.
          Padding(
            padding: const EdgeInsets.all(AppSpacing.screen),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
                    ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Oscuro')),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('Tamaño de texto: ${(_textScale * 100).round()} %', style: text.labelLarge),
                Slider(
                  value: _textScale,
                  min: 1,
                  max: 2,
                  divisions: 4,
                  label: '${(_textScale * 100).round()} %',
                  onChanged: (v) => setState(() => _textScale = v),
                ),
              ],
            ),
          ),

          const SectionHeader(title: 'Colores'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                _Swatch('Primario', scheme.primary, scheme.onPrimary),
                _Swatch('Secundario', scheme.secondary, scheme.onSecondary),
                _Swatch('Acento', scheme.tertiary, scheme.onTertiary),
                _Swatch('Superficie', scheme.surfaceContainerLow, scheme.onSurface),
                _Swatch('Éxito', status.success.color, status.success.onColor),
                _Swatch('Alerta', status.warning.color, status.warning.onColor),
                _Swatch('Error', status.error.color, status.error.onColor),
                _Swatch('Información', status.info.color, status.info.onColor),
              ],
            ),
          ),

          const SectionHeader(title: 'Tipografía'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Título grande', style: text.headlineSmall),
                Text('Título de pantalla', style: text.titleLarge),
                Text('Título de tarjeta', style: text.titleMedium),
                Text('Texto normal para leer los detalles de un registro.', style: text.bodyMedium),
                Text('Texto secundario: fecha, fuente o nota', style: text.bodySmall),
                Text('ETIQUETA', style: text.labelMedium),
              ],
            ),
          ),

          const SectionHeader(title: 'Botones'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                AppButton(label: 'Guardar', icon: Symbols.check, busy: _busy, onPressed: _simulateBusy),
                AppButton(label: 'Cancelar', variant: AppButtonVariant.secondary, onPressed: () {}),
                AppButton(label: 'Omitir', variant: AppButtonVariant.text, onPressed: () {}),
                AppButton(
                  label: 'Eliminar',
                  variant: AppButtonVariant.destructive,
                  icon: Symbols.delete_outline,
                  onPressed: () => showConfirmDialog(
                    context,
                    title: '¿Eliminar este registro?',
                    message: 'Pasa a la papelera y se borra a los 30 días.',
                    confirmLabel: 'Eliminar',
                    destructive: true,
                  ),
                ),
                const AppButton(label: 'Desactivado', onPressed: null),
              ],
            ),
          ),

          const SectionHeader(title: 'Campos'),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Column(
              children: [
                AppTextField(label: 'Nombre', required: true, hint: 'Como aparece en el documento'),
                SizedBox(height: AppSpacing.md),
                AppTextField(label: 'Dosis', helper: 'Por ejemplo: 500 mg cada 8 horas'),
                SizedBox(height: AppSpacing.md),
                AppTextField(label: 'Correo', errorText: 'Escribe un correo válido', initialValue: 'ana@'),
              ],
            ),
          ),

          const SectionHeader(title: 'Estados'),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                StatusChip(label: 'Activo', kind: StatusKind.success, icon: Symbols.check_circle_outline),
                StatusChip(label: 'Vence pronto', kind: StatusKind.warning, icon: Symbols.schedule),
                StatusChip(label: 'Grave', kind: StatusKind.error, icon: Symbols.priority_high),
                StatusChip(label: 'Nuevo', kind: StatusKind.info),
                StatusChip(label: 'Archivado'),
                AiSuggestBadge(),
              ],
            ),
          ),

          SectionHeader(title: 'Personas', actionLabel: 'Ver todas', onAction: () {}),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Column(
              children: [
                PersonCard(
                  name: 'Lucía Pérez',
                  subtitle: '4 años · Hija',
                  selected: true,
                  tags: const [StatusChip(label: 'Menor', kind: StatusKind.info)],
                  onTap: () {},
                ),
                PersonCard(
                  name: 'Andrés Gómez',
                  colorIndex: 1,
                  subtitle: '41 años · Cónyuge',
                  tags: const [StatusChip(label: 'Invitación pendiente', kind: StatusKind.warning)],
                  onTap: () {},
                ),
              ],
            ),
          ),

          const SectionHeader(title: 'Registros'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Column(
              children: [
                const RecordTile(
                  title: 'Amoxicilina 500 mg',
                  icon: Symbols.medication,
                  statusLabel: 'Activo',
                  subtitleParts: ['cada 8 horas', 'desde el 1 dic'],
                ),
                const Divider(),
                RecordTile(
                  title: 'Valoración psicológica',
                  icon: Symbols.description,
                  subtitleParts: const ['3 nov 2026'],
                  sensitive: true,
                  hasAttachment: true,
                  onTap: () {},
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ProposalCard(
            kindLabel: 'Resultado de laboratorio',
            imported: false,
            title: 'Hemoglobina 12,8 g/dL',
            summary: 'Tomado el 2 dic 2026',
            origin: 'Examen de sangre.pdf',
            onConfirm: () {},
            onEdit: () {},
            onDiscard: () {},
          ),

          const SectionHeader(title: 'Pantallas sin datos, con error y cargando'),
          SizedBox(
            height: 300,
            child: EmptyState(
              icon: Symbols.medication,
              title: 'Sin medicamentos',
              message: 'Agrega el primero con el botón +.',
              actionLabel: 'Agregar medicamento',
              onAction: () {},
            ),
          ),
          SizedBox(
            height: 200,
            child: ErrorState(message: 'No se pudo cargar la lista.', onRetry: () {}),
          ),
          const SizedBox(height: 160, child: LoadingState(message: 'Leyendo el documento…')),

          const SectionHeader(title: 'Hoja inferior y fecha'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                AppButton(
                  label: 'Abrir hoja',
                  variant: AppButtonVariant.secondary,
                  onPressed: () => _openSheet(context),
                ),
                AppButton(
                  label: 'Elegir fecha',
                  variant: AppButtonVariant.secondary,
                  icon: Symbols.event,
                  onPressed: () => showAppDatePicker(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _simulateBusy() async {
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _busy = false);
  }

  void _openSheet(BuildContext context) {
    showAppBottomSheet<void>(
      context,
      title: '¿Para quién es?',
      builder: (ctx) => Column(
        children: [
          PersonCard(name: 'Lucía Pérez', subtitle: '4 años · Hija', onTap: () => Navigator.pop(ctx)),
          PersonCard(
            name: 'Tomás Pérez',
            subtitle: '9 años · Hijo',
            colorIndex: 2,
            onTap: () => Navigator.pop(ctx),
          ),
          PersonCard(
            name: 'Rosa Gómez',
            subtitle: '78 años · A cargo',
            colorIndex: 3,
            onTap: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color, this.onColor);

  final String name;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) => Container(
    width: 104,
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadii.md),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Text(name, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: onColor)),
  );
}
