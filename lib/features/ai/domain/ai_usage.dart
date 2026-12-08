// Uso de IA por familia y día (Fase 6.4, D36), como lo ve el administrador en el portal.
// Solo conteos, tokens y costo: ningún dato de la persona.

/// Una fila de aiUsageDaily: un núcleo en un día.
class AiUsageDay {
  const AiUsageDay({
    required this.householdId,
    required this.date,
    this.calls = 0,
    this.errors = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.costUsd = 0,
    this.unpricedCalls = 0,
  });

  final String householdId;

  /// AAAA-MM-DD, hora de Colombia.
  final String date;
  final int calls;
  final int errors;
  final int inputTokens;
  final int outputTokens;
  final double costUsd;
  final int unpricedCalls;
}

/// Totales de un día para todas las familias.
class AiUsageTotal {
  const AiUsageTotal({
    required this.date,
    required this.calls,
    required this.errors,
    required this.tokens,
    required this.costUsd,
    required this.households,
    required this.unpricedCalls,
  });

  final String date;
  final int calls;
  final int errors;
  final int tokens;
  final double costUsd;
  final int households;
  final int unpricedCalls;
}

/// Suma por día, lo más reciente primero.
List<AiUsageTotal> totalsByDay(List<AiUsageDay> rows) {
  final byDate = <String, List<AiUsageDay>>{};
  for (final r in rows) {
    byDate.putIfAbsent(r.date, () => []).add(r);
  }
  final dates = byDate.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final d in dates)
      AiUsageTotal(
        date: d,
        calls: byDate[d]!.fold(0, (s, r) => s + r.calls),
        errors: byDate[d]!.fold(0, (s, r) => s + r.errors),
        tokens: byDate[d]!.fold(0, (s, r) => s + r.inputTokens + r.outputTokens),
        costUsd: byDate[d]!.fold(0.0, (s, r) => s + r.costUsd),
        households: byDate[d]!.map((r) => r.householdId).toSet().length,
        unpricedCalls: byDate[d]!.fold(0, (s, r) => s + r.unpricedCalls),
      ),
  ];
}

/// Familias que más gastan en el periodo: (núcleo, llamadas, costo), de mayor a menor costo.
List<(String, int, double)> topHouseholds(List<AiUsageDay> rows, {int limit = 5}) {
  final calls = <String, int>{};
  final cost = <String, double>{};
  for (final r in rows) {
    calls[r.householdId] = (calls[r.householdId] ?? 0) + r.calls;
    cost[r.householdId] = (cost[r.householdId] ?? 0) + r.costUsd;
  }
  final ids = calls.keys.toList()
    ..sort((a, b) {
      final c = cost[b]!.compareTo(cost[a]!);
      return c != 0 ? c : calls[b]!.compareTo(calls[a]!);
    });
  return [for (final id in ids.take(limit)) (id, calls[id]!, cost[id]!)];
}

/// "US$ 0,0123": cuatro decimales porque los costos por día son de centavos.
String usd(double v) => 'US\$ ${v.toStringAsFixed(4).replaceAll('.', ',')}';

/// Día de hoy (AAAA-MM-DD) en Colombia, igual que en el servidor.
String colombiaDay(DateTime now) =>
    now.toUtc().subtract(const Duration(hours: 5)).toIso8601String().substring(0, 10);
