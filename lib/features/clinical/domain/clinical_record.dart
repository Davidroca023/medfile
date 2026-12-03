// Registros clínicos estructurados (Fase 2.1), inspirados en FHIR:
// AllergyIntolerance, MedicationStatement, Condition e Immunization.
// Un solo modelo genérico con campos descritos por tipo, para no repetir pantallas.

enum FieldKind { text, longText, date, choice, toggle }

class FieldSpec {
  const FieldSpec(this.key, this.label, this.kind,
      {this.required = false, this.choices = const {}, this.hint});

  final String key;
  final String label;
  final FieldKind kind;
  final bool required;

  /// Para [FieldKind.choice]: valor guardado → texto visible.
  final Map<String, String> choices;
  final String? hint;
}

enum RecordType {
  allergy('allergies', 'Alergias', 'Alergia', 'substance'),
  medication('medications', 'Medicamentos', 'Medicamento', 'name'),
  condition('conditions', 'Diagnósticos', 'Diagnóstico', 'name'),
  immunization('immunizations', 'Vacunas', 'Vacuna', 'vaccine'),
  familyHistory('familyHistory', 'Antecedentes familiares', 'Antecedente', 'condition');

  const RecordType(this.collection, this.plural, this.singular, this.titleKey);

  /// Subcolección en persons/{pid}/...
  final String collection;
  final String plural;
  final String singular;

  /// Campo que se muestra como título en la lista.
  final String titleKey;

  /// Campo de fecha con el que se ordena la lista y la línea de tiempo.
  String get dateKey => switch (this) {
        RecordType.allergy => 'notedAt',
        RecordType.medication => 'startDate',
        RecordType.condition => 'onsetDate',
        RecordType.immunization => 'date',
        RecordType.familyHistory => 'notedAt', // sin fecha en el formulario: no va a la línea de tiempo
      };

  List<FieldSpec> get fields => switch (this) {
        RecordType.allergy => const [
            FieldSpec('substance', 'Sustancia o alimento', FieldKind.text, required: true,
                hint: 'p. ej. penicilina, maní, polen'),
            FieldSpec('reaction', 'Reacción', FieldKind.text, hint: 'p. ej. ronchas, dificultad para respirar'),
            FieldSpec('severity', 'Severidad', FieldKind.choice,
                choices: {'mild': 'Leve', 'moderate': 'Moderada', 'severe': 'Grave'}),
            FieldSpec('notedAt', 'Fecha en que se detectó', FieldKind.date),
            FieldSpec('notes', 'Notas', FieldKind.longText),
          ],
        RecordType.medication => const [
            FieldSpec('name', 'Medicamento', FieldKind.text, required: true),
            // D26: código ATC de la OMS, para que otros sistemas reconozcan el principio activo.
            FieldSpec('atc', 'Código ATC (opcional)', FieldKind.text, hint: 'p. ej. R03AC02'),
            FieldSpec('dose', 'Dosis', FieldKind.text, hint: 'p. ej. 5 ml, 500 mg'),
            FieldSpec('frequency', 'Frecuencia', FieldKind.text, hint: 'p. ej. cada 8 horas'),
            FieldSpec('startDate', 'Desde', FieldKind.date),
            FieldSpec('endDate', 'Hasta', FieldKind.date),
            FieldSpec('active', 'Lo toma actualmente', FieldKind.toggle),
            FieldSpec('notes', 'Notas', FieldKind.longText),
          ],
        RecordType.condition => const [
            FieldSpec('name', 'Diagnóstico', FieldKind.text, required: true),
            FieldSpec('icd10', 'Código CIE-10 (opcional)', FieldKind.text, hint: 'p. ej. J45.9'),
            FieldSpec('onsetDate', 'Fecha del diagnóstico', FieldKind.date),
            FieldSpec('status', 'Estado', FieldKind.choice,
                choices: {'active': 'Activo', 'resolved': 'Resuelto'}),
            FieldSpec('notes', 'Notas', FieldKind.longText),
          ],
        RecordType.immunization => const [
            FieldSpec('vaccine', 'Vacuna', FieldKind.text, required: true, hint: 'p. ej. Triple viral (SRP)'),
            FieldSpec('date', 'Fecha de aplicación', FieldKind.date, required: true),
            FieldSpec('doseNumber', 'Dosis', FieldKind.text, hint: 'p. ej. 1.ª, refuerzo'),
            FieldSpec('lot', 'Lote', FieldKind.text),
            FieldSpec('notes', 'Notas', FieldKind.longText),
          ],
        // Antecedentes de parientes que no tienen perfil en MedFile (FHIR FamilyMemberHistory).
        RecordType.familyHistory => const [
            FieldSpec('relative', 'Pariente', FieldKind.choice, required: true, choices: familyRelatives),
            FieldSpec('condition', 'Enfermedad o condición', FieldKind.text, required: true,
                hint: 'p. ej. diabetes tipo 2, hipertensión'),
            FieldSpec('icd10', 'Código CIE-10 (opcional)', FieldKind.text),
            FieldSpec('ageAtOnset', 'Edad en que apareció (opcional)', FieldKind.text, hint: 'p. ej. 45 años'),
            FieldSpec('notes', 'Notas', FieldKind.longText),
          ],
      };
}

/// Parientes para antecedentes familiares (lado paterno/materno importa para el riesgo hereditario).
const familyRelatives = {
  'paternal_grandfather': 'Abuelo paterno',
  'paternal_grandmother': 'Abuela paterna',
  'maternal_grandfather': 'Abuelo materno',
  'maternal_grandmother': 'Abuela materna',
  'father': 'Padre',
  'mother': 'Madre',
  'sibling': 'Hermano o hermana',
  'paternal_uncle_aunt': 'Tío o tía paterna',
  'maternal_uncle_aunt': 'Tío o tía materna',
  'other': 'Otro pariente',
};

class ClinicalRecord {
  const ClinicalRecord({
    required this.id,
    required this.type,
    required this.values,
    this.sourceDocId,
  });

  final String id;
  final RecordType type;

  /// Valores por clave de [FieldSpec]: String, DateTime o bool.
  final Map<String, Object?> values;

  /// Documento del que sale este dato (opcional).
  final String? sourceDocId;

  String get title => (values[type.titleKey] as String?) ?? '';
  DateTime? get date => values[type.dateKey] as DateTime?;

  /// Línea secundaria para listas.
  String get subtitle {
    String? choice(String key) {
      final spec = type.fields.firstWhere((f) => f.key == key);
      return spec.choices[values[key]];
    }

    String? fmt(DateTime? d) => d == null ? null : '${d.day}/${d.month}/${d.year}';
    final parts = switch (type) {
      RecordType.allergy => [values['reaction'] as String?, choice('severity')],
      RecordType.medication => [
          values['dose'] as String?,
          values['frequency'] as String?,
          if (values['active'] == true) 'en curso',
        ],
      RecordType.condition => [values['icd10'] as String?, choice('status'), fmt(date)],
      RecordType.immunization => [values['doseNumber'] as String?, fmt(date)],
      RecordType.familyHistory => [choice('relative'), values['ageAtOnset'] as String?],
    };
    return parts.whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
  }
}

/// Valida los obligatorios y devuelve el primer error en español, o null.
String? validateRecord(RecordType type, Map<String, Object?> values) {
  for (final f in type.fields.where((f) => f.required)) {
    final v = values[f.key];
    if (v == null || (v is String && v.trim().isEmpty)) return 'Falta: ${f.label}.';
  }
  final start = values['startDate'] as DateTime?;
  final end = values['endDate'] as DateTime?;
  if (start != null && end != null && end.isBefore(start)) {
    return 'La fecha "Hasta" no puede ser anterior a "Desde".';
  }
  return null;
}

abstract interface class ClinicalRepository {
  Stream<List<ClinicalRecord>> watch(String personId, RecordType type);

  /// Guarda y devuelve el id del registro.
  Future<String> save(String personId, RecordType type, Map<String, Object?> values,
      {String? id, String? sourceDocId});

  Future<void> delete(String personId, RecordType type, String id);
}

class ClinicalException implements Exception {
  const ClinicalException(this.message);
  final String message;
  @override
  String toString() => message;
}
