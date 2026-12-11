import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medfile/admin/admin_app.dart';
import 'package:medfile/core/app_info.dart';
import 'package:medfile/core/flavor.dart';
import 'package:medfile/features/ai/domain/ai_usage.dart';
import 'package:medfile/features/auth/domain/auth_user.dart';
import 'package:medfile/features/auth/presentation/auth_providers.dart';
import 'package:medfile/features/identity/domain/admin_inbox.dart';
import 'package:medfile/features/identity/domain/identity_check.dart';
import 'package:medfile/features/identity/presentation/identity_providers.dart';

// Solo datos ficticios.
final _checks = [
  PendingIdentityCheck(
    uid: 'u2',
    requestId: 'r2',
    fullName: 'Persona Reciente',
    idType: 'CC',
    idNumber: '000',
    submittedAt: DateTime(2026, 12, 7),
  ),
  PendingIdentityCheck(
    uid: 'u1',
    requestId: 'r1',
    fullName: 'Persona Antigua',
    idType: 'CC',
    idNumber: '000',
    submittedAt: DateTime(2026, 12, 1),
  ),
];
const _orgs = [
  Organization(id: 'o1', name: 'IPS Ficticia', nit: '900000000', type: 'ips', status: 'pending'),
  Organization(id: 'o2', name: 'EPS Activa', nit: '800000000', type: 'eps', status: 'active'),
];
const _software = [
  ApiClientInfo(id: 's1', name: 'Software Ficticio', nit: null, status: 'pending'),
  ApiClientInfo(id: 's2', name: 'Otro', nit: '1', status: 'active'),
];

const _usage = [
  AiUsageDay(
    householdId: 'hogar-aaaaaaaaaa',
    date: '2026-12-08',
    calls: 3,
    inputTokens: 3000,
    outputTokens: 600,
    costUsd: 0.0006,
  ),
  AiUsageDay(householdId: 'hogar-bbbb', date: '2026-12-08', calls: 1, errors: 1, costUsd: 0),
  AiUsageDay(
    householdId: 'hogar-aaaaaaaaaa',
    date: '2026-12-07',
    calls: 2,
    inputTokens: 2000,
    outputTokens: 400,
    costUsd: 0.0004,
  ),
];

List<Override> adminOverrides({AuthUser? user = const AuthUser(uid: 'admin1'), bool admin = true}) => [
  appInfoProvider.overrideWithValue(const AppInfo(flavor: Flavor.dev, firebaseProjectId: 'demo')),
  authStateProvider.overrideWith((ref) => Stream.value(user)),
  isAdminProvider.overrideWith((ref) => Stream.value(admin)),
  pendingChecksProvider.overrideWith((ref) => Stream.value(_checks)),
  organizationsProvider.overrideWith((ref) => Stream.value(_orgs)),
  apiClientsProvider.overrideWith((ref) => Stream.value(_software)),
  aiUsageProvider.overrideWith((ref) => Stream.value(_usage)),
  adminActionsProvider.overrideWith(
    (ref) => Stream.value([
      AdminActionEntry(
        id: 'a1',
        actorUid: 'admin1',
        action: 'identity.approve',
        targetType: 'identity',
        targetId: 'u0',
        at: DateTime(2026, 12, 2),
        result: 'approved',
      ),
    ]),
  ),
];

Future<void> _pump(WidgetTester tester, List<Override> overrides) async {
  await tester.pumpWidget(ProviderScope(overrides: overrides, child: const AdminApp()));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('buildAdminInbox', () {
    test('identidades más antiguas primero y solo lo pendiente', () {
      final tasks = buildAdminInbox(identities: _checks, organizations: _orgs, software: _software);
      expect(tasks.map((t) => t.id), ['u1', 'u2', 'o1', 's1']);
      expect(tasks.last.detail, 'Sin NIT registrado');
    });

    test('filtra por tipo', () {
      final tasks = buildAdminInbox(
        identities: _checks,
        organizations: _orgs,
        software: _software,
        only: {AdminTaskKind.organization},
      );
      expect(tasks.map((t) => t.id), ['o1']);
    });

    test('waitingLabel', () {
      final now = DateTime(2026, 12, 8, 10);
      expect(waitingLabel(DateTime(2026, 12, 8, 1), now), 'llegó hoy');
      expect(waitingLabel(DateTime(2026, 12, 7, 9), now), 'espera hace 1 día');
      expect(waitingLabel(DateTime(2026, 12, 1), now), 'espera hace 7 días');
    });

    test('etiquetas de acciones', () {
      AdminActionEntry e(String action, [String? result]) => AdminActionEntry(
        id: 'x',
        actorUid: 'a',
        action: action,
        targetType: 't',
        targetId: 'i',
        at: DateTime(2026),
        result: result,
      );
      expect(e('identity.reject').actionLabel, 'Rechazó una identidad');
      expect(e('organization.upsert', 'created').actionLabel, 'Registró una entidad');
      expect(e('organization.upsert', 'updated').actionLabel, 'Editó una entidad');
    });
  });

  group('uso de IA', () {
    test('suma por día y ordena familias por gasto', () {
      final days = totalsByDay(_usage);
      expect(days.map((d) => d.date), ['2026-12-08', '2026-12-07']);
      expect(days.first.calls, 4);
      expect(days.first.errors, 1);
      expect(days.first.households, 2);
      expect(days.first.tokens, 3600);
      final top = topHouseholds(_usage);
      expect(top.first.$1, 'hogar-aaaaaaaaaa');
      expect(top.first.$2, 5);
      expect(top.first.$3, closeTo(0.001, 1e-9));
    });

    test('día de Colombia y formato de dólares', () {
      expect(colombiaDay(DateTime.utc(2026, 12, 9, 4, 59)), '2026-12-08');
      expect(usd(0.0123), 'US\$ 0,0123');
    });
  });

  group('portal de administración', () {
    testWidgets('sin sesión pide iniciar con Google', (tester) async {
      await _pump(tester, adminOverrides(user: null));
      expect(find.text('Iniciar sesión con Google'), findsOneWidget);
    });

    testWidgets('una cuenta que no es administradora no entra', (tester) async {
      await _pump(tester, adminOverrides(admin: false));
      expect(find.text('Esta cuenta no es de administrador'), findsOneWidget);
      expect(find.text('Persona Antigua'), findsNothing);
    });

    testWidgets('el administrador ve la bandeja con lo pendiente', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, adminOverrides());
      expect(find.text('Persona Antigua'), findsOneWidget);
      expect(find.text('IPS Ficticia'), findsOneWidget);
      expect(find.text('Software Ficticio'), findsOneWidget);
      expect(find.text('EPS Activa'), findsNothing);
    });

    testWidgets('el registro muestra las acciones sin datos de la persona', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, adminOverrides());
      await tester.tap(find.text('Registro').first);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Aprobó una identidad'), findsOneWidget);
      expect(find.textContaining('Tú'), findsWidgets);
    });

    testWidgets('en pantalla angosta usa barra inferior', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, adminOverrides());
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    });

    testWidgets('IA y costos muestra el uso por día y las familias sin nombres', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, adminOverrides());
      await tester.tap(find.text('IA y costos').first);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Costo 30 días'), findsOneWidget);
      expect(find.text('US\$ 0,0010'), findsWidgets);
      expect(find.text('2026-12-07'), findsOneWidget);
      expect(find.text('Núcleo hogar-aa…'), findsOneWidget);
    });
  });
}
