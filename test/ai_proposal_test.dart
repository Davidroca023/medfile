import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/ai/domain/ai_proposal.dart';
import 'package:medfile/features/clinical/domain/clinical_record.dart';

void main() {
  test('una propuesta de alergia llena el formulario (y descarta valores inválidos)', () {
    const p = AiProposal(
      id: '1', type: ProposalType.allergy, documentId: 'd', model: 'm',
      values: {'substance': 'Penicilina', 'reaction': 'Ronchas', 'severity': 'severe', 'notedAt': '2026-11-20'},
    );
    final v = p.toFormValues();
    expect(v['substance'], 'Penicilina');
    expect(v['severity'], 'severe');
    expect(v['notedAt'], DateTime(2026, 11, 20));

    const bad = AiProposal(
      id: '2', type: ProposalType.allergy, documentId: 'd', model: 'm',
      values: {'substance': 'Maní', 'severity': 'gravísima', 'notedAt': 'ayer'},
    );
    expect(bad.toFormValues().containsKey('severity'), isFalse);
    expect(bad.toFormValues().containsKey('notedAt'), isFalse);
  });

  test('medicamento: fechas y "lo toma actualmente"', () {
    const p = AiProposal(
      id: '3', type: ProposalType.medication, documentId: 'd', model: 'm',
      values: {'name': 'Amoxicilina', 'dose': '5 ml', 'startDate': '2026-11-01', 'active': true},
    );
    expect(p.toFormValues(), {'name': 'Amoxicilina', 'dose': '5 ml', 'startDate': DateTime(2026, 11, 1), 'active': true});
    expect(p.summary, '5 ml · 2026-11-01');
  });

  test('resultado de laboratorio: resumen legible y sin formulario clínico', () {
    const p = AiProposal(
      id: '4', type: ProposalType.labResult, documentId: 'd', model: 'm',
      values: {'name': 'Hemoglobina', 'value': 13.5, 'unit': 'g/dL', 'refText': '12.0 - 15.5', 'date': '2026-11-20'},
    );
    expect(p.title, 'Hemoglobina');
    expect(p.summary, '13.5 g/dL · ref. 12.0 - 15.5 · 2026-11-20');
    expect(p.toFormValues(), isEmpty);
  });

  test('correspondencia entre tipos de registro y de propuesta', () {
    expect(proposalTypeFor(RecordType.immunization), ProposalType.immunization);
    expect(proposalTypeFor(RecordType.familyHistory), isNull);
    expect(ProposalType.condition.recordType, RecordType.condition);
  });
}
