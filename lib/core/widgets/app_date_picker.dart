import 'package:material_ui/material_ui.dart';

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
