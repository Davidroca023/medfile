// Mayoría de edad (D18): cálculo local de fechas para mostrar avisos. Las decisiones (avisos,
// solo lectura de 90 días, invitación) las aplica el servidor.
import 'household.dart';

const comingOfAgeWindowDays = 90;
const custodyDays = 90;

DateTime? adultAt(String birthDate) {
  final b = DateTime.tryParse(birthDate);
  return b == null ? null : DateTime(b.year + 18, b.month, b.day);
}

/// Días calendario que faltan para los 18 (0 el día del cumpleaños, negativo después).
int? daysUntilAdult(String birthDate, DateTime now) {
  final at = adultAt(birthDate);
  if (at == null) return null;
  return at.difference(DateTime(now.year, now.month, now.day)).inDays;
}

enum ComingOfAgeStage {
  /// No aplica: ya maneja su historia o faltan más de 90 días.
  none,

  /// Faltan 90 días o menos: los acudientes pueden invitarla.
  upcoming,

  /// Ya cumplió 18 sin entrar: los acudientes tienen solo lectura por 90 días.
  custody,

  /// Pasaron los 90 días: nadie más la ve hasta que entre.
  closed,
}

ComingOfAgeStage comingOfAgeStage(PersonSummary p, DateTime now) {
  if (p.lifecycle == 'independent') return ComingOfAgeStage.none;
  final d = daysUntilAdult(p.birthDate, now);
  if (d == null || d > comingOfAgeWindowDays) return ComingOfAgeStage.none;
  if (d > 0) return ComingOfAgeStage.upcoming;
  if (d >= -custodyDays) return ComingOfAgeStage.custody;
  return ComingOfAgeStage.closed;
}

String comingOfAgeMessage(PersonSummary p, DateTime now) {
  final d = daysUntilAdult(p.birthDate, now) ?? 0;
  final at = adultAt(p.birthDate)!;
  String fmt(DateTime x) => '${x.day}/${x.month}/${x.year}';
  final name = p.fullName.split(' ').first;
  return switch (comingOfAgeStage(p, now)) {
    ComingOfAgeStage.upcoming =>
      '$name cumple 18 años ${d == 1 ? 'mañana' : 'en $d días'} (${fmt(at)}). '
          'Invítala para que tome el control de su historia.',
    ComingOfAgeStage.custody => d == 0
        ? '¡$name cumple 18 años hoy! Tienes solo lectura hasta el '
            '${fmt(at.add(const Duration(days: custodyDays)))}. Invítala para que tome el control de su historia.'
        : '$name ya cumplió 18 años. Tienes solo lectura hasta el '
            '${fmt(at.add(const Duration(days: custodyDays)))}. Invítala para que tome el control de su historia.',
    ComingOfAgeStage.closed => '$name es mayor de edad y aún no ha entrado a MedFile. '
        'Invítala para que tome el control de su historia.',
    ComingOfAgeStage.none => '',
  };
}
