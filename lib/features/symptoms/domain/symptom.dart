// Síntomas con nota de voz opcional (Fase 2.4). Sin transcripción en esta fase:
// el dictado del sistema podría enviar el audio a terceros (decisión de la Fase 2).
import 'dart:typed_data';

/// Severidad. Se guarda por nombre ('mild' | 'moderate' | 'severe'); la etiqueta visible es la
/// misma que en alergias (Fase 2.2): Leve, Moderada, Grave.
enum Severity {
  mild('Leve'),
  moderate('Moderada'),
  severe('Grave');

  const Severity(this.label);
  final String label;

  /// Lee el valor guardado en Firestore; si falta o no se reconoce, Leve.
  static Severity fromStored(Object? raw) => Severity.values.asNameMap()[raw] ?? Severity.mild;
}

class Symptom {
  const Symptom({
    required this.id,
    required this.description,
    required this.severity,
    required this.onset,
    this.endDate,
    this.audioPath,
    this.audioSeconds,
  });

  final String id;
  final String description;
  final Severity severity;
  final DateTime onset;
  final DateTime? endDate;

  /// Ruta en Storage: persons/{pid}/symptoms/{id}/audio.m4a
  final String? audioPath;
  final int? audioSeconds;

  bool get ongoing => endDate == null;
}

class NewSymptom {
  const NewSymptom({
    required this.description,
    required this.severity,
    required this.onset,
    this.endDate,
    this.audio,
    this.audioSeconds,
  });

  final String description;
  final Severity severity;
  final DateTime onset;
  final DateTime? endDate;

  /// Audio AAC (.m4a) grabado en el teléfono; se sube y se borra el temporal.
  final Uint8List? audio;
  final int? audioSeconds;
}

/// Duración máxima de una nota de voz.
const maxAudioSeconds = 180;

String? validateSymptom(NewSymptom s) {
  if (s.description.trim().isEmpty && s.audio == null) {
    return 'Describe el síntoma o graba una nota de voz.';
  }
  if (s.endDate != null && s.endDate!.isBefore(s.onset)) {
    return 'La fecha de fin no puede ser anterior al inicio.';
  }
  return null;
}

abstract interface class SymptomRepository {
  Stream<List<Symptom>> watch(String personId);
  Future<void> add(String personId, NewSymptom s);
  Future<void> markEnded(String personId, String id, DateTime end);
  Future<void> delete(String personId, Symptom s);
  Future<Uint8List> downloadAudio(String path);
}

class SymptomException implements Exception {
  const SymptomException(this.message);
  final String message;
  @override
  String toString() => message;
}
