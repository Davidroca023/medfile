import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/clinical/domain/clinical_record.dart';
import 'package:medfile/features/documents/domain/medical_document.dart';
import 'package:medfile/features/growth/domain/growth.dart';
import 'package:medfile/features/timeline/domain/timeline.dart';

void main() {
  MedicalDocument docAt(String id, DateTime d, {DateTime? deletedAt}) => MedicalDocument(
        id: id, personId: 'p1', title: 'Doc $id', category: 'laboratorio', examDate: d,
        status: DocumentStatus.ready, files: const [], deletedAt: deletedAt);

  final records = [
    ClinicalRecord(id: 'v1', type: RecordType.immunization,
        values: {'vaccine': 'Triple viral', 'date': DateTime(2025, 6, 1)}),
    const ClinicalRecord(id: 'a1', type: RecordType.allergy, values: {'substance': 'Maní'}), // sin fecha
  ];
  final measures = [
    Measurement(id: 'w', indicator: GrowthIndicator.weight, value: 20, date: DateTime(2026, 1, 10)),
    Measurement(id: 'h', indicator: GrowthIndicator.height, value: 115, date: DateTime(2026, 1, 10)),
  ];

  test('ordena de lo más reciente a lo más antiguo y omite lo que no tiene fecha o está en la papelera', () {
    final t = buildTimeline(
      personId: 'p1',
      documents: [docAt('1', DateTime(2026, 3, 5)), docAt('2', DateTime(2024, 1, 1), deletedAt: DateTime(2026))],
      records: records,
      measurements: measures,
    );
    expect(t.map((e) => e.kind), [TimelineKind.document, TimelineKind.measurement, TimelineKind.immunization]);
    expect(t.first.route, '/persona/p1/documentos/1');
    expect(t[2].route, '/persona/p1/registros/immunization/v1');
  });

  test('las medidas del mismo día van juntas', () {
    final t = buildTimeline(personId: 'p1', measurements: measures);
    expect(t, hasLength(1));
    expect(t.single.subtitle, contains('Peso 20.0 kg'));
    expect(t.single.subtitle, contains('Talla 115.0 cm'));
  });

  test('filtra por tipo', () {
    final t = buildTimeline(personId: 'p1', records: records, measurements: measures,
        only: {TimelineKind.immunization});
    expect(t.single.title, 'Vacuna: Triple viral');
  });

  test('encabezado de mes en español', () {
    expect(monthHeader(DateTime(2026, 3, 5)), 'marzo de 2026');
  });
}
