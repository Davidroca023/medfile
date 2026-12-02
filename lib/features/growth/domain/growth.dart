// Crecimiento (Fase 2.2): medidas y puntaje z según los patrones de la OMS.
// Método LMS (Cole) con el ajuste de la OMS para |z| > 3 en peso e IMC.
// Todo se calcula en el teléfono: ningún dato sale del dispositivo para esto.
import 'dart:math' as math;

enum GrowthIndicator {
  weight('weight', 'Peso', 'kg', 'Peso para la edad', maxMonths: 120),
  height('height', 'Talla', 'cm', 'Talla para la edad', maxMonths: 228),
  head('head', 'Perímetro cefálico', 'cm', 'Perímetro cefálico para la edad', maxMonths: 60),
  bmi('bmi', 'IMC', 'kg/m²', 'IMC para la edad', minMonths: 61, maxMonths: 228);

  const GrowthIndicator(this.asset, this.label, this.unit, this.chartTitle,
      {this.minMonths = 0, required this.maxMonths});

  /// Prefijo del archivo en assets/who/ (p. ej. weight_f.json).
  final String asset;
  final String label;
  final String unit;
  final String chartTitle;

  /// Rango de edad (meses) con curvas de la OMS.
  final int minMonths;
  final int maxMonths;

  /// La OMS ajusta las colas extremas solo en peso e IMC.
  bool get adjustsTails => this == GrowthIndicator.weight || this == GrowthIndicator.bmi;
}

/// Medidas que se registran (el IMC se calcula con peso y talla del mismo día).
const measuredIndicators = [GrowthIndicator.weight, GrowthIndicator.height, GrowthIndicator.head];

class LmsPoint {
  const LmsPoint(this.months, this.l, this.m, this.s);
  final double months;
  final double l;
  final double m;
  final double s;

  factory LmsPoint.fromJson(Map<String, dynamic> j) => LmsPoint(
      (j['m'] as num).toDouble(), (j['l'] as num).toDouble(), (j['mu'] as num).toDouble(), (j['s'] as num).toDouble());

  /// Valor que corresponde al puntaje [z].
  double valueAt(double z) =>
      l == 0 ? m * math.exp(s * z) : m * math.pow(1 + l * s * z, 1 / l).toDouble();
}

/// Tabla LMS de un indicador y sexo, ordenada por edad.
class LmsTable {
  LmsTable(List<LmsPoint> points) : points = [...points]..sort((a, b) => a.months.compareTo(b.months));
  final List<LmsPoint> points;

  double get minMonths => points.first.months;
  double get maxMonths => points.last.months;

  /// Interpolación lineal entre meses. Null fuera del rango.
  LmsPoint? at(double months) {
    if (months < minMonths || months > maxMonths) return null;
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i], b = points[i + 1];
      if (months >= a.months && months <= b.months) {
        final t = b.months == a.months ? 0.0 : (months - a.months) / (b.months - a.months);
        double lerp(double x, double y) => x + (y - x) * t;
        return LmsPoint(months, lerp(a.l, b.l), lerp(a.m, b.m), lerp(a.s, b.s));
      }
    }
    return points.last;
  }
}

/// Puntaje z de un valor medido.
double zScore(LmsPoint p, double value, {bool adjustTails = false}) {
  final z = p.l == 0
      ? math.log(value / p.m) / p.s
      : (math.pow(value / p.m, p.l) - 1) / (p.l * p.s);
  if (!adjustTails || z.abs() <= 3) return z.toDouble();
  // Ajuste de la OMS: fuera de ±3 DE la distancia se mide en unidades de la DE entre 2 y 3.
  if (z > 3) {
    final sd3 = p.valueAt(3), sd2 = p.valueAt(2);
    return 3 + (value - sd3) / (sd3 - sd2);
  }
  final sd3 = p.valueAt(-3), sd2 = p.valueAt(-2);
  return -3 + (value - sd3) / (sd2 - sd3);
}

/// Percentil (0–100) de un puntaje z (distribución normal estándar).
double percentile(double z) => 100 * _normalCdf(z);

double _normalCdf(double x) {
  // Aproximación de Abramowitz y Stegun 7.1.26 (error < 1.5e-7).
  final t = 1 / (1 + 0.3275911 * x.abs() / math.sqrt2);
  final y = 1 -
      (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) *
          t *
          math.exp(-x * x / 2);
  return x >= 0 ? (1 + y) / 2 : (1 - y) / 2;
}

/// Edad en meses (con decimales) entre el nacimiento y la fecha de la medida.
double ageInMonths(DateTime birth, DateTime at) => at.difference(birth).inDays / 30.4375;

/// Lectura en lenguaje sencillo; no es un diagnóstico.
String interpret(GrowthIndicator ind, double z) {
  if (z > 3 || z < -3) return 'Muy lejos del promedio: consúltalo con el pediatra';
  if (z > 2 || z < -2) return 'Fuera del rango habitual: coméntalo con el pediatra';
  return 'Dentro del rango habitual';
}

class Measurement {
  const Measurement({
    required this.id,
    required this.indicator,
    required this.value,
    required this.date,
    this.sourceDocId,
  });

  final String id;
  final GrowthIndicator indicator;
  final double value;
  final DateTime date;
  final String? sourceDocId;
}

/// IMC calculado con peso y talla tomados el mismo día.
List<Measurement> deriveBmi(List<Measurement> all) {
  final weights = {for (final m in all.where((m) => m.indicator == GrowthIndicator.weight)) _day(m.date): m};
  final out = <Measurement>[];
  for (final h in all.where((m) => m.indicator == GrowthIndicator.height)) {
    final w = weights[_day(h.date)];
    if (w == null || h.value <= 0) continue;
    final meters = h.value / 100;
    out.add(Measurement(
      id: 'bmi-${w.id}-${h.id}',
      indicator: GrowthIndicator.bmi,
      value: w.value / (meters * meters),
      date: h.date,
    ));
  }
  return out;
}

String _day(DateTime d) => '${d.year}-${d.month}-${d.day}';

/// Sexo para elegir la tabla de la OMS. Null si no hay curvas aplicables.
String? whoSex(String sexAtBirth) => switch (sexAtBirth) {
      'female' => 'f',
      'male' => 'm',
      _ => null,
    };

abstract interface class GrowthRepository {
  Stream<List<Measurement>> watch(String personId);

  /// Guarda las medidas no nulas de una misma fecha.
  Future<void> add(String personId, DateTime date, Map<GrowthIndicator, double> values, {String? sourceDocId});

  Future<void> delete(String personId, String id);
}

class GrowthException implements Exception {
  const GrowthException(this.message);
  final String message;
  @override
  String toString() => message;
}
