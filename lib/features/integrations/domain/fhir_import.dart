// Importar un archivo FHIR R4 que entrega una clínica u otro sistema (Fase 6.2, D26).
// Puro (sin Firebase): convierte el Bundle en propuestas que la familia revisa en "Por revisar".
// Nada entra a la historia sin confirmación (decisión C del plan 6.2).
import '../../ai/domain/ai_proposal.dart';

typedef Json = Map<String, Object?>;

/// Máximo de propuestas por archivo (un archivo enorme se revisa por partes).
const maxImportItems = 300;

/// Tamaño máximo del archivo.
const maxImportBytes = 5 * 1024 * 1024;

class ImportedItem {
  const ImportedItem(this.type, this.values);
  final ProposalType type;

  /// Valores con las mismas claves que los formularios; fechas como AAAA-MM-DD.
  final Map<String, Object?> values;
}

class FhirImportResult {
  const FhirImportResult({required this.items, required this.skipped, this.patientName});

  final List<ImportedItem> items;

  /// Recursos que no se importan, por tipo (p. ej. Encounter: 3).
  final Map<String, int> skipped;

  /// Nombre del paciente del archivo, para que la familia confirme que es la persona correcta.
  final String? patientName;
}

class FhirImportException implements Exception {
  const FhirImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

String? _str(Object? v) {
  final s = v is String ? v.trim() : null;
  return s == null || s.isEmpty ? null : s;
}

List<Object?> _list(Object? v) => v is List ? v : const [];
Json _map(Object? v) => v is Map ? Map<String, Object?>.from(v) : const {};

/// Texto de un CodeableConcept: text, o el display / código del primer coding.
String? _concept(Object? cc) {
  final c = _map(cc);
  if (_str(c['text']) case final t?) return t;
  for (final coding in _list(c['coding'])) {
    final m = _map(coding);
    if (_str(m['display']) case final d?) return d;
  }
  for (final coding in _list(c['coding'])) {
    if (_str(_map(coding)['code']) case final code?) return code;
  }
  return null;
}

String? _codeFrom(Object? cc, bool Function(String system) match) {
  for (final coding in _list(_map(cc)['coding'])) {
    final m = _map(coding);
    final system = _str(m['system']) ?? '';
    if (match(system)) return _str(m['code']);
  }
  return null;
}

/// AAAA-MM-DD de un dateTime FHIR (acepta año o año-mes: se completa con 01).
String? _date(Object? v) {
  final s = _str(v);
  if (s == null) return null;
  final m = RegExp(r'^(\d{4})(?:-(\d{2}))?(?:-(\d{2}))?').firstMatch(s);
  if (m == null) return null;
  return '${m.group(1)}-${m.group(2) ?? '01'}-${m.group(3) ?? '01'}';
}

num? _num(Object? v) => v is num ? v : null;

List<Json> _resources(Json root) {
  if (root['resourceType'] == 'Bundle') {
    return [
      for (final e in _list(root['entry']))
        if (_map(_map(e)['resource']) case final r when r.isNotEmpty) r,
    ];
  }
  return [root];
}

FhirImportResult parseFhirForImport(Object? decoded) {
  final root = _map(decoded);
  final type = root['resourceType'];
  if (type is! String) throw const FhirImportException('El archivo no es FHIR: falta "resourceType".');
  final items = <ImportedItem>[];
  final skipped = <String, int>{};
  String? patientName;

  void skip(String t) => skipped[t] = (skipped[t] ?? 0) + 1;

  for (final r in _resources(root)) {
    final rt = _str(r['resourceType']) ?? 'Desconocido';
    switch (rt) {
      case 'Patient':
        final name = _map(_list(r['name']).firstOrNull);
        final parts = [..._list(name['given']).whereType<String>(), ?_str(name['family'])];
        patientName ??= _str(name['text']) ?? _str(parts.join(' '));
      case 'AllergyIntolerance':
        final substance = _concept(r['code']);
        if (substance == null) {
          skip(rt);
          continue;
        }
        final reaction = _map(_list(r['reaction']).firstOrNull);
        final severity = _str(reaction['severity']);
        items.add(ImportedItem(ProposalType.allergy, {
          'substance': substance,
          'reaction': ?_concept(_list(reaction['manifestation']).firstOrNull),
          if (const {'mild', 'moderate', 'severe'}.contains(severity)) 'severity': severity,
          'notedAt': ?(_date(r['onsetDateTime']) ?? _date(r['recordedDate'])),
        }));
      case 'MedicationStatement' || 'MedicationRequest':
        final name = _concept(r['medicationCodeableConcept']) ?? _str(_map(r['medicationReference'])['display']);
        if (name == null) {
          skip(rt);
          continue;
        }
        final period = _map(r['effectivePeriod']);
        final dosage = _map(_list(r['dosage'] ?? r['dosageInstruction']).firstOrNull);
        items.add(ImportedItem(ProposalType.medication, {
          'name': name,
          'atc': ?_codeFrom(r['medicationCodeableConcept'], (s) => s.toLowerCase().contains('atc')),
          'dose': ?_str(dosage['text']),
          'startDate': ?(_date(period['start']) ?? _date(r['effectiveDateTime']) ?? _date(r['authoredOn'])),
          'endDate': ?_date(period['end']),
          'active': r['status'] == 'active',
        }));
      case 'Condition':
        final name = _concept(r['code']);
        if (name == null) {
          skip(rt);
          continue;
        }
        final clinical = _codeFrom(r['clinicalStatus'], (_) => true);
        items.add(ImportedItem(ProposalType.condition, {
          'name': name,
          'icd10': ?_codeFrom(r['code'], (s) => s.toLowerCase().contains('icd-10') || s.toLowerCase().contains('cie')),
          'onsetDate': ?(_date(r['onsetDateTime']) ?? _date(r['recordedDate'])),
          if (clinical == 'active' || clinical == 'recurrence' || clinical == 'relapse') 'status': 'active',
          if (clinical == 'resolved' || clinical == 'remission' || clinical == 'inactive') 'status': 'resolved',
        }));
      case 'Immunization':
        final vaccine = _concept(r['vaccineCode']);
        if (vaccine == null || r['status'] == 'not-done') {
          skip(rt);
          continue;
        }
        final protocol = _map(_list(r['protocolApplied']).firstOrNull);
        items.add(ImportedItem(ProposalType.immunization, {
          'vaccine': vaccine,
          'date': ?_date(r['occurrenceDateTime']),
          'doseNumber': ?(_str(protocol['doseNumberString']) ?? _num(protocol['doseNumberPositiveInt'])?.toString()),
          'lot': ?_str(r['lotNumber']),
        }));
      case 'Observation':
        final isLab = _list(r['category']).any((c) => _codeFrom(c, (_) => true) == 'laboratory');
        final name = _concept(r['code']);
        final qty = _map(r['valueQuantity']);
        final range = _map(_list(r['referenceRange']).firstOrNull);
        if (!isLab || name == null || (qty.isEmpty && _str(r['valueString']) == null)) {
          skip(rt);
          continue;
        }
        items.add(ImportedItem(ProposalType.labResult, {
          'name': name,
          'value': ?_num(qty['value']),
          'unit': ?(_str(qty['unit']) ?? _str(qty['code'])),
          'valueText': ?_str(r['valueString']),
          'refLow': ?_num(_map(range['low'])['value']),
          'refHigh': ?_num(_map(range['high'])['value']),
          'refText': ?_str(range['text']),
          'date': ?(_date(r['effectiveDateTime']) ?? _date(_map(r['effectivePeriod'])['start'])),
        }));
      default:
        skip(rt);
    }
    if (items.length > maxImportItems) {
      throw const FhirImportException('El archivo tiene demasiados datos (más de $maxImportItems). Pide uno más corto.');
    }
  }
  return FhirImportResult(items: items, skipped: skipped, patientName: patientName);
}
