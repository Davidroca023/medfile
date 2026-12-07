/// Resultados de laboratorio confirmados (persons/{pid}/observations, categoría 'lab') y sus
/// tendencias en el tiempo (Fase 3.4). Sin dependencias de Firebase.
library;

import '../../clinical/domain/clinical_record.dart' show FieldKind, FieldSpec;

class LabResult {
  const LabResult({
    required this.id,
    required this.name,
    required this.date,
    this.value,
    this.valueText,
    this.unit,
    this.refLow,
    this.refHigh,
    this.refText,
    this.sourceDocId,
    this.manual = false,
  });

  final String id;
  final String name;
  final DateTime date;
  final double? value;
  final String? valueText;
  final String? unit;
  final double? refLow;
  final double? refHigh;
  final String? refText;
  final String? sourceDocId;

  /// Escrito a mano por la familia (source: 'manual', Fase 2.2), no confirmado desde un documento.
  final bool manual;

  /// Clave para agrupar el mismo examen aunque se haya escrito distinto ("Glucosa", "GLUCOSA").
  String get key => labKey(name);

  LabFlag get flag {
    final v = value;
    if (v == null) return LabFlag.unknown;
    if (refLow != null && v < refLow!) return LabFlag.low;
    if (refHigh != null && v > refHigh!) return LabFlag.high;
    if (refLow == null && refHigh == null) return LabFlag.unknown;
    return LabFlag.normal;
  }

  String get valueLabel => value != null
      ? '${formatNumber(value!)}${unit == null || unit!.isEmpty ? '' : ' $unit'}'
      : (valueText ?? '—');

  String? get rangeLabel {
    if (refLow != null && refHigh != null) return '${formatNumber(refLow!)} – ${formatNumber(refHigh!)}';
    if (refLow != null) return '> ${formatNumber(refLow!)}';
    if (refHigh != null) return '< ${formatNumber(refHigh!)}';
    return refText;
  }
}

enum LabFlag {
  low('Bajo'),
  normal('En rango'),
  high('Alto'),
  unknown('Sin rango');

  const LabFlag(this.label);
  final String label;
}

/// Todos los resultados de un mismo examen, ordenados del más antiguo al más reciente.
class LabSeries {
  LabSeries(this.results);

  final List<LabResult> results;

  LabResult get latest => results.last;
  String get name => latest.name;

  /// Unidad más usada: solo se grafican los valores con esa unidad para no mezclar escalas.
  String? get mainUnit {
    final counts = <String?, int>{};
    for (final r in results.where((r) => r.value != null)) {
      final u = r.unit?.trim();
      counts[u] = (counts[u] ?? 0) + 1;
    }
    if (counts.isEmpty) return latest.unit;
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  List<LabResult> get plottable =>
      [for (final r in results) if (r.value != null && r.unit?.trim() == mainUnit) r];

  /// Resultados con otra unidad que no se grafican (se muestran en la lista).
  int get otherUnitCount => results.where((r) => r.value != null && r.unit?.trim() != mainUnit).length;

  /// Rango de referencia del resultado más reciente que lo tenga, para la banda del gráfico.
  ({double? low, double? high}) get referenceBand {
    for (final r in plottable.reversed) {
      if (r.refLow != null || r.refHigh != null) return (low: r.refLow, high: r.refHigh);
    }
    return (low: null, high: null);
  }

  /// Cambio entre los dos últimos valores graficables (null si hay menos de dos).
  double? get lastChange {
    final p = plottable;
    if (p.length < 2) return null;
    return p.last.value! - p[p.length - 2].value!;
  }
}

/// Agrupa por examen; las series quedan ordenadas por la fecha de su último resultado (recientes primero).
List<LabSeries> groupLabResults(Iterable<LabResult> results) {
  final byKey = <String, List<LabResult>>{};
  for (final r in results) {
    byKey.putIfAbsent(r.key, () => []).add(r);
  }
  final series = [
    for (final list in byKey.values) LabSeries(list..sort((a, b) => a.date.compareTo(b.date))),
  ];
  series.sort((a, b) => b.latest.date.compareTo(a.latest.date));
  return series;
}

/// Minúsculas, sin tildes, sin signos y sin espacios repetidos.
String labKey(String name) {
  const from = 'áéíóúüñàèìòù';
  const to = 'aeiouunaeiou';
  final buf = StringBuffer();
  for (final ch in name.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    buf.write(i >= 0 ? to[i] : ch);
  }
  return buf.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

String formatNumber(double v) {
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  return v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceAll('.', ',');
}

// ---------- Resultado escrito a mano (Fase 2.2) ----------

/// Campos del formulario "Agregar resultado", con el mismo patrón que los registros clínicos.
const labFormFields = [
  FieldSpec('name', 'Examen', FieldKind.text, required: true, hint: 'p. ej. Glucosa, Hemoglobina'),
  FieldSpec('value', 'Valor', FieldKind.text, required: true, hint: 'p. ej. 92 o Negativo'),
  FieldSpec('unit', 'Unidad', FieldKind.text, hint: 'p. ej. mg/dL'),
  FieldSpec('date', 'Fecha del examen', FieldKind.date, required: true),
  FieldSpec('refLow', 'Rango de referencia: mínimo (opcional)', FieldKind.text, hint: 'p. ej. 70'),
  FieldSpec('refHigh', 'Rango de referencia: máximo (opcional)', FieldKind.text, hint: 'p. ej. 100'),
];

/// Número escrito por la persona: acepta coma o punto decimal ("5,4", "5.4"). null si no es un número.
double? parseLabNumber(String raw) {
  final t = raw.trim().replaceAll(' ', '');
  if (!RegExp(r'^[-+]?\d+([.,]\d+)?$').hasMatch(t)) return null;
  return double.tryParse(t.replaceAll(',', '.'));
}

/// Resultado de laboratorio escrito a mano. Se guarda con la misma forma que los confirmados.
class NewLabResult {
  const NewLabResult({
    required this.name,
    required this.date,
    this.value,
    this.valueText,
    this.unit,
    this.refLow,
    this.refHigh,
  });

  final String name;
  final DateTime date;

  /// Valor numérico, o [valueText] si es cualitativo ("Negativo", "Reactivo").
  final double? value;
  final String? valueText;
  final String? unit;
  final double? refLow;
  final double? refHigh;

  /// Valida y convierte los valores del formulario. Devuelve el resultado o un mensaje de error.
  static ({NewLabResult? result, String? error}) fromForm(Map<String, Object?> v, {DateTime? now}) {
    String text(String k) => ((v[k] as String?) ?? '').trim();
    final name = text('name');
    final rawValue = text('value');
    final date = v['date'] as DateTime?;
    if (name.isEmpty) return (result: null, error: 'Escribe el nombre del examen.');
    if (name.length > 120) return (result: null, error: 'El nombre del examen es muy largo.');
    if (rawValue.isEmpty) return (result: null, error: 'Escribe el valor del resultado.');
    if (rawValue.length > 120) return (result: null, error: 'El valor es muy largo.');
    if (date == null) return (result: null, error: 'Elige la fecha del examen.');
    final today = now ?? DateTime.now();
    if (date.isAfter(DateTime(today.year, today.month, today.day, 23, 59, 59))) {
      return (result: null, error: 'La fecha del examen no puede ser futura.');
    }
    double? range(String k) => text(k).isEmpty ? null : parseLabNumber(text(k));
    for (final k in ['refLow', 'refHigh']) {
      if (text(k).isNotEmpty && range(k) == null) {
        return (result: null, error: 'El rango de referencia debe ser un número (p. ej. 70 o 5,4).');
      }
    }
    final low = range('refLow'), high = range('refHigh');
    if (low != null && high != null && low > high) {
      return (result: null, error: 'El mínimo del rango no puede ser mayor que el máximo.');
    }
    final number = parseLabNumber(rawValue);
    final unit = text('unit');
    return (
      result: NewLabResult(
        name: name,
        date: date,
        value: number,
        valueText: number == null ? rawValue : null,
        unit: unit.isEmpty ? null : unit,
        refLow: low,
        refHigh: high,
      ),
      error: null,
    );
  }
}
