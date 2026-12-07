import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/household/presentation/household_providers.dart';
import 'package:medfile/features/household/presentation/invitation_widgets.dart';

final now = DateTime(2026, 12, 7, 12);

HouseholdInvitation inv({String? emailStatus, int days = 14, String status = 'pending'}) => HouseholdInvitation(
  id: 'inv-1',
  personId: 'p-mama',
  status: status,
  expiresAt: now.add(Duration(days: days)),
  emailStatus: emailStatus,
);

class FakeHouseholdRepository implements HouseholdRepository {
  final resent = <String>[];
  bool sendOk = true;

  @override
  Future<bool> resendInvitation({required String householdId, required String invitationId}) async {
    resent.add('$householdId/$invitationId');
    return sendOk;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> pump(WidgetTester tester, HouseholdInvitation invitation, FakeHouseholdRepository repo) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [
          householdRepositoryProvider.overrideWithValue(repo),
          householdIdProvider.overrideWith((ref) => Stream.value('hogar-1')),
        ],
        child: MaterialApp(
          home: Scaffold(body: InvitationEmailStatus(invitation: invitation, now: now)),
        ),
      ),
    );

void main() {
  group('estado del correo de invitación', () {
    test('enviado, fallido, enviando y vencido', () {
      expect(inv(emailStatus: 'sent').emailState(now), InvitationEmailState.sent);
      expect(inv(emailStatus: 'failed').emailState(now), InvitationEmailState.failed);
      expect(inv().emailState(now), InvitationEmailState.sending);
      expect(inv(emailStatus: 'sent', days: -1).emailState(now), InvitationEmailState.expired);
      expect(InvitationEmailState.sent.label, 'Le enviamos un correo');
      expect(InvitationEmailState.failed.label, 'No se pudo enviar el correo');
      expect(InvitationEmailState.expired.label, 'Invitación vencida');
    });

    test('solo se reenvía si está pendiente y vigente', () {
      expect(inv(emailStatus: 'failed').canResend(now), isTrue);
      expect(inv(emailStatus: 'failed', days: -1).canResend(now), isFalse);
      expect(inv(emailStatus: 'sent', status: 'accepted').canResend(now), isFalse);
    });
  });

  testWidgets('correo fallido: muestra el estado y "Reenviar" llama al servidor', (tester) async {
    final repo = FakeHouseholdRepository();
    await pump(tester, inv(emailStatus: 'failed'), repo);
    await tester.pump();
    expect(find.text('No se pudo enviar el correo'), findsOneWidget);
    await tester.tap(find.text('Reenviar'));
    await tester.pumpAndSettle();
    expect(repo.resent, ['hogar-1/inv-1']);
    expect(find.text('Le enviamos el correo de nuevo.'), findsOneWidget);
  });

  testWidgets('invitación vencida: sin botón de reenviar', (tester) async {
    await pump(tester, inv(emailStatus: 'sent', days: -1), FakeHouseholdRepository());
    expect(find.text('Invitación vencida'), findsOneWidget);
    expect(find.text('Reenviar'), findsNothing);
  });

  testWidgets('correo enviado: muestra "Le enviamos un correo" y permite reenviar', (tester) async {
    await pump(tester, inv(emailStatus: 'sent'), FakeHouseholdRepository());
    expect(find.text('Le enviamos un correo'), findsOneWidget);
    expect(find.text('Reenviar'), findsOneWidget);
  });

  testWidgets('sin estado de correo (creada antes de activar el correo): también se puede reenviar', (tester) async {
    await pump(tester, inv(), FakeHouseholdRepository());
    expect(find.text('Enviando el correo de invitación…'), findsOneWidget);
    expect(find.text('Reenviar'), findsOneWidget);
  });
}
