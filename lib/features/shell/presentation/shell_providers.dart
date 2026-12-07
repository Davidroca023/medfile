import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Interruptor "Diseño anterior" (Fase 4): solo se puede activar en la compilación dev.
/// Devuelve el Inicio y la ficha de antes de la Fase 4 para comparar o volver atrás mientras
/// se prueban los bloques. Vive en memoria: al reiniciar la app vuelve el diseño nuevo.
final legacyDesignProvider = NotifierProvider<LegacyDesign, bool>(LegacyDesign.new);

class LegacyDesign extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// Última persona abierta en Salud: la pestaña Salud vuelve a ella.
final lastPersonIdProvider = NotifierProvider<LastPersonId, String?>(LastPersonId.new);

class LastPersonId extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? personId) {
    if (personId != state) state = personId;
  }
}
