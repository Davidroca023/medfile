import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'design/gallery_page.dart';
import 'flavor.dart';
import '../features/ai/presentation/review_page.dart';
import '../features/shell/presentation/app_shell.dart';
import '../features/ai/presentation/family_review_page.dart';
import '../features/documents/presentation/family_documents_page.dart';
import '../features/shell/presentation/shell_providers.dart';
import '../features/auth/presentation/auth_providers.dart';
import '../features/auth/presentation/sign_in_page.dart';
import '../features/auth/presentation/unlock_page.dart';
import '../features/clinical/domain/clinical_record.dart';
import '../features/clinical/presentation/record_form_page.dart';
import '../features/clinical/presentation/records_page.dart';
import '../features/documents/presentation/document_viewer_page.dart';
import '../features/growth/presentation/growth_page.dart';
import '../features/labs/presentation/labs_page.dart';
import '../features/integrations/presentation/software_page.dart';
import '../features/share/presentation/share_page.dart';
import '../features/symptoms/presentation/symptoms_page.dart';
import '../features/timeline/presentation/timeline_page.dart';
import '../features/documents/presentation/documents_page.dart';
import '../features/documents/presentation/file_source.dart';
import '../features/documents/presentation/upload_document_page.dart';
import '../features/home/presentation/home_page.dart';
import '../features/household/presentation/add_person_page.dart';
import '../features/household/presentation/care_widgets.dart';
import '../features/household/presentation/create_household_page.dart';
import '../features/household/presentation/family_page.dart';
import '../features/household/presentation/household_providers.dart';
import '../features/household/presentation/invite_spouse_page.dart';
import '../features/household/presentation/person_access_page.dart';
import '../features/household/presentation/person_detail_page.dart';
import '../features/health/presentation/health_page.dart';
import '../features/identity/presentation/admin_page.dart';
import '../features/account/presentation/account_page.dart';
import '../features/identity/presentation/verify_identity_page.dart';
import '../features/onboarding/presentation/onboarding.dart';

abstract final class Routes {
  static const signIn = '/login';
  static const unlock = '/desbloquear';
  static const home = '/';
  static const loading = '/cargando';
  static const createHousehold = '/crear-nucleo';

  /// Paso 3 del primer uso (IA opcional), justo después de crear el núcleo (Fase 7.1).
  static const welcomeAi = '/bienvenida/ia';
  static const addPerson = '/agregar-persona';
  static const inviteSpouse = '/invitar';
  static const addCaredAdult = '/agregar-adulto-a-cargo';
  static const verifyIdentity = '/verificar-identidad';
  static const account = '/mi-cuenta';
  static const admin = '/administracion';
  static String person(String personId) => '/persona/$personId';

  /// Vistas de toda la familia (Fase 1): pestañas Documentos y Por revisar.
  static const documents = '/documentos';
  static const review = '/por-revisar';

  /// Entrada de la pestaña Salud: redirige a `/persona/:pid` (ver `healthTabRedirect`).
  static const health = '/salud';
}

/// Navegador raíz: las pantallas de detalle se abren encima de la barra inferior.
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Decide a dónde ir según la sesión, el bloqueo y el núcleo. Devuelve null si se queda.
/// `hasHousehold` es null mientras se consulta.
String? resolveRedirect({
  required String location,
  required bool authKnown,
  required bool signedIn,
  required bool locked,
  bool? hasHousehold,
  bool welcomeAi = false,
}) {
  String? goTo(String target) => location == target ? null : target;

  if (!authKnown) return goTo(Routes.loading);
  if (!signedIn) return goTo(Routes.signIn);
  if (hasHousehold == null) return goTo(Routes.loading);
  // Sin núcleo todavía no hay datos de salud: el primer uso no pide huella (D39).
  if (!hasHousehold) return goTo(Routes.createHousehold);
  if (locked) return goTo(Routes.unlock);

  // Con núcleo: cualquier pantalla de la app, salvo las de acceso.
  const gates = {Routes.signIn, Routes.unlock, Routes.loading, Routes.createHousehold};
  if (!gates.contains(location)) return null;
  // Recién creado el núcleo, el primer uso termina con el paso de la IA opcional.
  return welcomeAi ? Routes.welcomeAi : Routes.home;
}

final routerProvider = Provider<GoRouter>((ref) {
  // Avisa al router cuando cambia la sesión, el bloqueo o el núcleo.
  final refresh = ValueNotifier<int>(0);
  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.listen(appLockProvider, (_, _) => refresh.value++);
  ref.listen(householdIdProvider, (_, _) => refresh.value++);
  ref.listen(welcomeAiPendingProvider, (_, _) => refresh.value++);

  // Interruptor "Diseño anterior" (Fase 4, solo dev): cambia el árbol de rutas, con las mismas direcciones.
  final legacy = ref.watch(legacyDesignProvider);
  final showGallery = ref.read(appInfoProvider).flavor == Flavor.dev;

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.loading,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final household = ref.read(householdIdProvider);
      return resolveRedirect(
        location: state.matchedLocation,
        authKnown: auth.hasValue,
        signedIn: auth.value != null,
        locked: ref.read(appLockProvider),
        hasHousehold: household.hasValue ? household.value != null : null,
        welcomeAi: ref.read(welcomeAiPendingProvider),
      );
    },
    routes: legacy ? _legacyRoutes(showGallery) : _shellRoutes(showGallery),
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

String _pid(GoRouterState state) => state.pathParameters['pid']!;

/// Pantallas fuera de la barra inferior: acceso, altas, cuenta y administración.
List<RouteBase> _standaloneRoutes(bool showGallery) => [
  GoRoute(path: Routes.signIn, builder: (_, _) => const SignInPage()),
  GoRoute(path: Routes.unlock, builder: (_, _) => const UnlockPage()),
  GoRoute(path: Routes.createHousehold, builder: (_, _) => const CreateHouseholdPage()),
  GoRoute(path: Routes.welcomeAi, builder: (_, _) => const WelcomeAiPage()),
  GoRoute(path: Routes.addPerson, builder: (_, _) => const AddPersonPage()),
  GoRoute(path: Routes.inviteSpouse, builder: (_, _) => const InviteSpousePage()),
  GoRoute(path: Routes.addCaredAdult, builder: (_, _) => const AddCaredAdultPage()),
  GoRoute(path: Routes.verifyIdentity, builder: (_, _) => const VerifyIdentityPage()),
  GoRoute(path: Routes.account, builder: (_, _) => const AccountPage()),
  GoRoute(path: Routes.admin, builder: (_, _) => const AdminPage()),
  // Galería del sistema de diseño (Fase 3): solo en la compilación dev.
  if (showGallery) GoRoute(path: DesignGalleryPage.route, builder: (_, _) => const DesignGalleryPage()),
  GoRoute(
    path: Routes.loading,
    builder: (_, _) => const Scaffold(body: Center(child: CircularProgressIndicator())),
  ),
];

/// Pantallas de detalle de una persona, con sus direcciones de siempre (`/persona/:pid/...`).
/// Van al nivel superior para abrirse encima de cualquier pestaña y volver a ella al cerrar.
List<RouteBase> _personDetailRoutes() => [
  GoRoute(
    path: '/persona/:pid/acceso',
    builder: (_, s) => PersonAccessPage(personId: _pid(s)),
  ),
  GoRoute(
    path: '/persona/:pid/por-revisar',
    builder: (_, s) => ReviewPage(personId: _pid(s)),
  ),
  GoRoute(
    path: '/persona/:pid/compartir',
    builder: (_, s) => SharePage(personId: _pid(s)),
  ),
  GoRoute(
    path: '/persona/:pid/software',
    builder: (_, s) => SoftwarePage(personId: _pid(s)),
  ),
  GoRoute(
    path: '/persona/:pid/familia',
    builder: (_, s) => FamilyPage(personId: _pid(s)),
  ),
  GoRoute(
    path: '/persona/:pid/sintomas',
    builder: (_, s) => SymptomsPage(personId: _pid(s)),
  ),
  GoRoute(
    path: '/persona/:pid/linea-de-tiempo',
    builder: (_, s) => TimelinePage(personId: _pid(s)),
  ),
  GoRoute(
    path: '/persona/:pid/laboratorio',
    builder: (_, s) => LabsPage(personId: _pid(s)),
    routes: [
      GoRoute(
        path: ':labKey',
        builder: (_, s) => LabTrendPage(personId: _pid(s), labKey: s.pathParameters['labKey']!),
      ),
    ],
  ),
  GoRoute(
    path: '/persona/:pid/crecimiento',
    builder: (_, s) => GrowthPage(personId: _pid(s)),
  ),
  GoRoute(
    path: '/persona/:pid/registros/:tipo',
    builder: (_, s) =>
        RecordsPage(personId: _pid(s), type: RecordType.values.byName(s.pathParameters['tipo']!)),
    routes: [
      GoRoute(
        path: 'nuevo',
        builder: (_, s) {
          final extra = s.extra is Map ? s.extra! as Map : const {};
          return RecordFormPage(
            personId: _pid(s),
            type: RecordType.values.byName(s.pathParameters['tipo']!),
            prefill: (extra['prefill'] as Map?)?.cast<String, Object?>(),
            proposalId: extra['proposalId'] as String?,
            sourceDocId: extra['sourceDocId'] as String?,
          );
        },
      ),
      GoRoute(
        path: ':recordId',
        builder: (_, s) => RecordFormPage(
          personId: _pid(s),
          type: RecordType.values.byName(s.pathParameters['tipo']!),
          recordId: s.pathParameters['recordId'],
        ),
      ),
    ],
  ),
  GoRoute(
    path: '/persona/:pid/documentos',
    builder: (_, s) =>
        DocumentsPage(personId: _pid(s), initialTrash: s.uri.queryParameters['papelera'] == '1'),
    routes: [
      GoRoute(
        path: 'nuevo',
        builder: (_, s) => UploadDocumentPage(
          personId: _pid(s),
          source: FileSource.values.asNameMap()[s.uri.queryParameters['fuente']] ?? FileSource.pdf,
        ),
      ),
      GoRoute(
        path: ':docId',
        builder: (_, s) => DocumentViewerPage(personId: _pid(s), documentId: s.pathParameters['docId']!),
      ),
    ],
  ),
];

/// Diseño anterior (antes de la Fase 4): sin barra inferior, Inicio y ficha de siempre.
List<RouteBase> _legacyRoutes(bool showGallery) => [
  GoRoute(path: Routes.home, builder: (_, _) => const HomePage()),
  GoRoute(
    path: '/persona/:pid',
    builder: (_, s) => PersonDetailPage(personId: _pid(s)),
  ),
  ..._personDetailRoutes(),
  ..._standaloneRoutes(showGallery),
];

/// Diseño MyHealth (Fase 4): barra inferior con Inicio, Salud, +, Documentos y Por revisar.
List<RouteBase> _shellRoutes(bool showGallery) => [
  StatefulShellRoute.indexedStack(
    builder: (_, state, shell) => AppShell(shell: shell, personId: state.pathParameters['pid']),
    branches: [
      StatefulShellBranch(
        routes: [GoRoute(path: Routes.home, builder: (_, _) => const HomePage())],
      ),
      StatefulShellBranch(
        routes: [
          GoRoute(path: Routes.health, redirect: healthTabRedirect),
          GoRoute(
            path: '/persona/:pid',
            builder: (_, s) => HealthPage(personId: _pid(s)),
          ),
        ],
      ),
      StatefulShellBranch(
        routes: [GoRoute(path: Routes.documents, builder: (_, _) => const FamilyDocumentsPage())],
      ),
      StatefulShellBranch(
        routes: [GoRoute(path: Routes.review, builder: (_, _) => const FamilyReviewPage())],
      ),
    ],
  ),
  ..._personDetailRoutes(),
  ..._standaloneRoutes(showGallery),
];
