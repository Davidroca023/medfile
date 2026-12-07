import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medfile/features/ai/data/proposals_repository.dart';
import 'package:medfile/features/ai/domain/ai_proposal.dart';
import 'package:medfile/features/ai/presentation/review_page.dart';
import 'package:medfile/features/clinical/domain/clinical_record.dart';
import 'package:medfile/features/clinical/presentation/clinical_providers.dart';
import 'package:medfile/features/documents/presentation/documents_providers.dart';

/// Registra las llamadas: deben ser las mismas que hacía "Por revisar" antes de la Fase 2.4.
class FakeProposals implements ProposalsRepository {
  final calls = <String>[];
  @override
  Future<void> reject(String personId, String id) async => calls.add('reject $id');
  @override
  Future<void> markAccepted(String personId, String id, String recordPath) async =>
      calls.add('markAccepted $id $recordPath');
  @override
  Future<void> acceptLabResult(String personId, AiProposal p, {double? value, String? unit}) async =>
      calls.add('acceptLabResult ${p.id} $value $unit');
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeClinical implements ClinicalRepository {
  final saved = <(RecordType, Map<String, Object?>, String?)>[];
  String? error;
  @override
  Future<String> save(String personId, RecordType type, Map<String, Object?> values,
      {String? id, String? sourceDocId}) async {
    if (error != null) throw ClinicalException(error!);
    saved.add((type, values, sourceDocId));
    return 'nuevo-1';
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const allergy = AiProposal(
  id: 'pa', type: ProposalType.allergy, values: {'substance': 'Penicilina', 'reaction': 'Ronchas'},
  documentId: 'doc-1', model: 'm');
const lab = AiProposal(
  id: 'pl', type: ProposalType.labResult, values: {'name': 'Glucosa', 'value': 92, 'unit': 'mg/dL'},
  documentId: 'doc-1', model: 'm');

Future<(FakeProposals, FakeClinical)> pump(WidgetTester tester, List<AiProposal> list) async {
  final proposals = FakeProposals();
  final clinical = FakeClinical();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      pendingProposalsProvider('p1').overrideWith((ref) => Stream.value(list)),
      documentsProvider('p1').overrideWith((ref) => Stream.value(const [])),
      proposalsRepositoryProvider.overrideWithValue(proposals),
      clinicalRepositoryProvider.overrideWithValue(clinical),
    ],
    child: const MaterialApp(home: ReviewPage(personId: 'p1')),
  ));
  await tester.pumpAndSettle();
  return (proposals, clinical);
}

void main() {
  testWidgets('Confirmar una alergia guarda igual que el formulario y marca la propuesta', (tester) async {
    final (proposals, clinical) = await pump(tester, [allergy]);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(clinical.saved.single.$1, RecordType.allergy);
    expect(clinical.saved.single.$2['substance'], 'Penicilina');
    expect(clinical.saved.single.$3, 'doc-1');
    expect(proposals.calls, ['markAccepted pa persons/p1/allergies/nuevo-1']);
  });

  testWidgets('si falta un dato obligatorio, no marca nada y sugiere Corregir', (tester) async {
    final (proposals, clinical) = await pump(tester, [allergy]);
    clinical.error = 'Falta la sustancia.';
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(proposals.calls, isEmpty);
    expect(find.textContaining('Usa "Corregir"'), findsOneWidget);
  });

  testWidgets('Confirmar un laboratorio usa los valores propuestos; Descartar rechaza', (tester) async {
    final (proposals, _) = await pump(tester, [lab]);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(proposals.calls, ['acceptLabResult pl null null']);
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(proposals.calls.last, 'reject pl');
  });

  testWidgets('Corregir un laboratorio abre el diálogo de valor y unidad', (tester) async {
    final (proposals, _) = await pump(tester, [lab]);
    await tester.tap(find.text('Corregir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Valor'), '95,5');
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmar').last);
    await tester.pumpAndSettle();
    expect(proposals.calls, ['acceptLabResult pl 95.5 mg/dL']);
  });
}
