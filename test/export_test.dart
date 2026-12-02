import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/features/clinical/domain/clinical_record.dart';
import 'package:medfile/features/documents/domain/medical_document.dart';
import 'package:medfile/features/export/domain/history_report.dart';
import 'package:medfile/features/export/presentation/export_pdf.dart';
import 'package:medfile/features/growth/domain/growth.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/labs/domain/lab.dart';

MedicalDocument doc(String id, String category, {DateTime? deletedAt}) => MedicalDocument(
      id: id,
      personId: 'p1',
      title: 'Documento $id',
      category: category,
      examDate: DateTime(2026, 5, 1),
      status: DocumentStatus.values.first,
      files: const [],
      deletedAt: deletedAt,
    );

void main() {
  const person = PersonSummary(personId: 'p1', fullName: 'Ana Ficticia', birthDate: '2016-03-10', sexAtBirth: 'female');

  HistoryReport build() => buildHistoryReport(
        person: person,
        now: DateTime(2026, 12, 2),
        records: {
          RecordType.allergy: [
            const ClinicalRecord(id: 'a', type: RecordType.allergy, values: {'substance': 'Maní', 'severity': 'severe'}),
          ],
          RecordType.medication: [
            ClinicalRecord(id: 'm1', type: RecordType.medication, values: {'name': 'Viejo', 'startDate': DateTime(2025)}),
            ClinicalRecord(id: 'm2', type: RecordType.medication, values: {'name': 'Actual', 'active': true, 'startDate': DateTime(2024)}),
          ],
        },
        measurements: [
          Measurement(id: 'w', indicator: GrowthIndicator.weight, value: 30, date: DateTime(2026, 6, 1)),
          Measurement(id: 'h', indicator: GrowthIndicator.height, value: 130, date: DateTime(2026, 6, 1)),
        ],
        labs: groupLabResults([
          LabResult(id: 'l', name: 'Glucosa', date: DateTime(2026, 10, 3), value: 108, unit: 'mg/dL', refLow: 70, refHigh: 100),
        ]),
        documents: [
          doc('1', 'laboratorio'),
          doc('2', 'patologia_genetica'),
          doc('3', 'consulta', deletedAt: DateTime(2026, 11, 1)),
        ],
      );

  test('arma las secciones con los datos de la persona', () {
    final r = build();
    final byTitle = {for (final s in r.sections) s.title: s};
    expect(byTitle['Datos de la persona']!.rows, anyElement(equals(['Edad', '10 años'])));
    expect(byTitle['Datos de la persona']!.rows, anyElement(equals(['Sexo al nacer', 'Femenino'])));
    expect(byTitle['Alergias']!.rows.single, ['Maní', '', 'Grave', '']);
    expect(byTitle['Medicamentos']!.rows.first.first, 'Actual'); // los activos primero
    expect(byTitle['Diagnósticos']!.rows, isEmpty);
    // Peso, talla e IMC calculado en la misma fila.
    expect(byTitle['Crecimiento']!.rows.single, ['01/06/2026', '30,0', '130,0', '', '17,8']);
    expect(byTitle['Laboratorio (último resultado de cada examen)']!.rows.single,
        ['Glucosa', '108 mg/dL', '70 – 100', '03/10/2026', 'Alto']);
  });

  test('excluye documentos sensibles y de la papelera', () {
    final docs = build().sections.last;
    expect(docs.rows.map((r) => r[2]), ['Documento 1']);
    expect(docs.note, contains('1 documento(s) sensible(s)'));
  });

  test('genera un PDF válido con tildes', () async {
    final bytes = await renderHistoryPdf(build());
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
    expect(pdfSafe('70 – 100 ≥ “x”'), '70 - 100 >= "x"');
    expect(pdfSafe('Maní ñ'), 'Maní ñ');
  });
}
