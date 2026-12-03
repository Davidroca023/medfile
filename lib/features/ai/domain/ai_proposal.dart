// Propuestas de la IA pendientes de revisión humana (Fase 3.3).
import '../../clinical/domain/clinical_record.dart';

enum ProposalType { labResult, condition, medication, allergy, immunization }

extension ProposalTypeInfo on ProposalType {
  String get label => switch (this) {
        ProposalType.labResult => 'Resultado de laboratorio',
        ProposalType.condition => 'Diagnóstico',
        ProposalType.medication => 'Medicamento',
        ProposalType.allergy => 'Alergia',
        ProposalType.immunization => 'Vacuna',
      };

  /// Tipo de registro clínico equivalente (los resultados de laboratorio van a "observations").
  RecordType? get recordType => switch (this) {
        ProposalType.labResult => null,
        ProposalType.condition => RecordType.condition,
        ProposalType.medication => RecordType.medication,
        ProposalType.allergy => RecordType.allergy,
        ProposalType.immunization => RecordType.immunization,
      };
}

ProposalType? proposalTypeFor(RecordType t) => switch (t) {
      RecordType.condition => ProposalType.condition,
      RecordType.medication => ProposalType.medication,
      RecordType.allergy => ProposalType.allergy,
      RecordType.immunization => ProposalType.immunization,
      RecordType.familyHistory => null,
    };

class AiProposal {
  const AiProposal({
    required this.id,
    required this.type,
    required this.values,
    required this.documentId,
    required this.model,
    this.source = 'ai',
    this.sourceLabel,
  });

  final String id;
  final ProposalType type;
  final Map<String, Object?> values;
  final String documentId;
  final String model;

  /// 'ai' (lectura de un documento) o 'fhir_import' (archivo FHIR importado, D26).
  final String source;

  /// Nombre del archivo importado (solo importaciones).
  final String? sourceLabel;

  bool get isImport => source == 'fhir_import';

  String get title => switch (type) {
        ProposalType.labResult => (values['name'] as String?) ?? '',
        ProposalType.condition => (values['name'] as String?) ?? '',
        ProposalType.medication => (values['name'] as String?) ?? '',
        ProposalType.allergy => (values['substance'] as String?) ?? '',
        ProposalType.immunization => (values['vaccine'] as String?) ?? '',
      };

  String get summary {
    String? s(String k) => values[k]?.toString();
    final parts = switch (type) {
      ProposalType.labResult => [
          [s('value') ?? s('valueText'), s('unit')].whereType<String>().join(' '),
          if (s('refText') != null) 'ref. ${s('refText')}',
          s('date'),
        ],
      ProposalType.condition => [s('icd10'), s('onsetDate')],
      ProposalType.medication => [s('dose'), s('frequency'), s('startDate')],
      ProposalType.allergy => [s('reaction'), s('severity')],
      ProposalType.immunization => [s('doseNumber'), s('date')],
    };
    return parts.whereType<String>().where((p) => p.trim().isNotEmpty).join(' · ');
  }

  /// Valores listos para el formulario del registro clínico (fechas como DateTime).
  Map<String, Object?> toFormValues() {
    final rt = type.recordType;
    if (rt == null) return {};
    final out = <String, Object?>{};
    for (final f in rt.fields) {
      final v = values[f.key];
      if (v == null) continue;
      if (f.kind == FieldKind.date) {
        final d = DateTime.tryParse(v.toString());
        if (d != null) out[f.key] = d;
      } else if (f.kind == FieldKind.choice) {
        if (f.choices.containsKey(v)) out[f.key] = v;
      } else if (f.kind == FieldKind.toggle) {
        out[f.key] = v == true;
      } else {
        out[f.key] = v.toString();
      }
    }
    return out;
  }
}
