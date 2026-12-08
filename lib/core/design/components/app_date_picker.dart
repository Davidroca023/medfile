import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Selector de fecha común de la app (Fase 2.3). Por defecto no permite fechas futuras.
///
/// - [yearsBack]: cuántos años hacia atrás se puede elegir (desde el 1 de enero de ese año).
/// - [yearsAhead]: 0 = hasta hoy; más de 0 = hasta el 1 de enero de dentro de esos años.
/// - [initialDate]: fecha inicial; se ajusta a los límites para no fallar.
///
/// El idioma lo da la app: desde la Fase 3 es español de Colombia (`main.dart`), así que el
/// calendario sale en español sin configurar nada aquí.
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  DateTime? initialDate,
  int yearsBack = 110,
  int yearsAhead = 0,
  String? helpText,
}) {
  final now = DateTime.now();
  final first = DateTime(now.year - yearsBack);
  final last = yearsAhead > 0 ? DateTime(now.year + yearsAhead) : now;
  var initial = initialDate ?? now;
  if (initial.isBefore(first)) initial = first;
  if (initial.isAfter(last)) initial = last;
  return showDatePicker(
    context: context,
    firstDate: first,
    lastDate: last,
    initialDate: initial,
    helpText: helpText,
  );
}

/// Campo de fecha con el mismo aspecto que los campos de texto (Fase 4.5): etiqueta arriba,
/// la fecha elegida adentro y el calendario al tocarlo. Con [onClear], muestra "Quitar fecha".
class AppDateField extends StatelessWidget {
  const AppDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onPick,
    this.onClear,
    this.required = false,
    this.hint = 'Elegir fecha',
  });

  final String label;
  final DateTime? value;

  /// Abre el calendario; quien lo usa decide los límites con [showAppDatePicker].
  final VoidCallback onPick;
  final VoidCallback? onClear;
  final bool required;
  final String hint;

  static String format(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final text = value == null ? null : format(value!);
    return Semantics(
      button: true,
      label: '$label: ${text ?? 'sin fecha'}',
      hint: required ? 'Obligatorio' : null,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPick,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          isEmpty: value == null,
          decoration: InputDecoration(
            labelText: required ? '$label *' : label,
            hintText: hint,
            prefixIcon: const Icon(Symbols.event),
            suffixIcon: value != null && onClear != null
                ? IconButton(tooltip: 'Quitar fecha', icon: const Icon(Symbols.clear), onPressed: onClear)
                : null,
          ),
          child: text == null ? null : Text(text),
        ),
      ),
    );
  }
}
