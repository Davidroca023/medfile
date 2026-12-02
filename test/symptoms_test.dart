import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/symptoms/domain/symptom.dart';
import 'package:medfile/features/timeline/domain/timeline.dart';

void main() {
  test('un síntoma necesita descripción o nota de voz', () {
    final now = DateTime(2026, 12, 2);
    expect(validateSymptom(NewSymptom(description: ' ', severity: Severity.mild, onset: now)), isNotNull);
    expect(validateSymptom(NewSymptom(description: 'Tos', severity: Severity.mild, onset: now)), isNull);
    expect(
      validateSymptom(NewSymptom(description: '', severity: Severity.mild, onset: now, audio: Uint8List(10))),
      isNull,
    );
  });

  test('la fecha de fin no puede ser anterior al inicio', () {
    expect(
      validateSymptom(NewSymptom(
          description: 'Fiebre', severity: Severity.moderate, onset: DateTime(2026, 12, 2), endDate: DateTime(2026, 12, 1))),
      isNotNull,
    );
  });

  test('los síntomas aparecen en la línea de tiempo', () {
    final t = buildTimeline(personId: 'p1', symptoms: [
      Symptom(id: 's1', description: '', severity: Severity.severe, onset: DateTime(2026, 11, 30), audioPath: 'x'),
    ]);
    expect(t.single.kind, TimelineKind.symptom);
    expect(t.single.title, 'Síntoma: nota de voz');
    expect(t.single.subtitle, 'Fuerte · con nota de voz');
  });
}
