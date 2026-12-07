import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'design/gallery_page.dart';
import 'flavor.dart';
import '../features/ai/presentation/review_page.dart';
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
import '../features/household/presentation/person_detail_page.dart';
import '../features/identity/presentation/admin_page.dart';
import '../features/account/presentation/account_page.dart';
import '../features/identity/presentation/verify_identity_page.dart';

abstract final class Routes {
  static const signIn = '/login';
  static const unlock = '/desbloquear';
  static const home = '/';
  static const loading = '/cargando';
  static const createHousehold = '/crear-nucleo';
  static const addPerson = '/agregar-persona';
  static const inviteSpouse = '/invitar';
  static const addCaredAdult = '/agregar-adulto-a-cargo';
  static const verifyIdentity = '/verificar-identidad';
  static const account = '/mi-cuenta';
  static const admin = '/administracion';
  static String person(String personId) => '/persona/$personId';
}

/// Decide a dónde ir según la sesión, el bloqueo y el núcleo. Devuelve null si se queda.
/// `hasHousehold` es null mientras se consulta.
String? resolveRedirect({
  required String location,
  required bool authKnown,
  required bool signedIn,
  required bool locked,
  bool? hasHousehold,
}) {
  String? goTo(String target) => location == target ? null : target;

  if (!authKnown) return goTo(Routes.loading);
  if (!signedIn) return goTo(Routes.signIn);
  if (locked) return goTo(Routes.unlock);
  if (hasHousehold == null) return goTo(Routes.loading);
  if (!hasHousehold) return goTo(Routes.createHousehold);

  // Con núcleo: cualquier pantalla de la app, salvo las de acceso.
  const gates = {Routes.signIn, Routes.unlock, Routes.loading, Routes.createHousehold};
  return gates.contains(location) ? Routes.home : null;
}

final routerProvider = Provider<GoRouter>((ref) {
  // Avisa al router cuando cambia la sesión, el bloqueo o el núcleo.
  final refresh = ValueNotifier<int>(0);
  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.listen(appLockProvider, (_, _) => refresh.value++);
  ref.listen(householdIdProvider, (_, _) => refresh.value++);

  final router = GoRouter(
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
      );
    },
    routes: [
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInPage()),
      GoRoute(path: Routes.unlock, builder: (_, _) => const UnlockPage()),
      GoRoute(path: Routes.home, builder: (_, _) => const HomePage()),
      GoRoute(path: Routes.createHousehold, builder: (_, _) => const CreateHouseholdPage()),
      GoRoute(path: Routes.addPerson, builder: (_, _) => const AddPersonPage()),
      GoRoute(path: Routes.inviteSpouse, builder: (_, _) => const InviteSpousePage()),
      GoRoute(path: Routes.addCaredAdult, builder: (_, _) => const AddCaredAdultPage()),
      GoRoute(path: Routes.verifyIdentity, builder: (_, _) => const VerifyIdentityPage()),
      GoRoute(path: Routes.account, builder: (_, _) => const AccountPage()),
      GoRoute(path: Routes.admin, builder: (_, _) => const AdminPage()),
      // Galería del sistema de diseño (Fase 3): solo en la compilación dev.
      if (ref.read(appInfoProvider).flavor == Flavor.dev)
        GoRoute(path: DesignGalleryPage.route, builder: (_, _) => const DesignGalleryPage()),
      GoRoute(
        path: '/persona/:pid',
        builder: (_, state) => PersonDetailPage(personId: state.pathParameters['pid']!),
        routes: [
          GoRoute(
            path: 'por-revisar',
            builder: (_, state) => ReviewPage(personId: state.pathParameters['pid']!),
          ),
          GoRoute(
            path: 'compartir',
            builder: (_, state) => SharePage(personId: state.pathParameters['pid']!),
          ),
          GoRoute(
            path: 'software',
            builder: (_, state) => SoftwarePage(personId: state.pathParameters['pid']!),
          ),
          GoRoute(
            path: 'familia',
            builder: (_, state) => FamilyPage(personId: state.pathParameters['pid']!),
          ),
          GoRoute(
            path: 'sintomas',
            builder: (_, state) => SymptomsPage(personId: state.pathParameters['pid']!),
          ),
          GoRoute(
            path: 'linea-de-tiempo',
            builder: (_, state) => TimelinePage(personId: state.pathParameters['pid']!),
          ),
          GoRoute(
            path: 'laboratorio',
            builder: (_, state) => LabsPage(personId: state.pathParameters['pid']!),
            routes: [
              GoRoute(
                path: ':labKey',
                builder: (_, state) =>
                    LabTrendPage(personId: state.pathParameters['pid']!, labKey: state.pathParameters['labKey']!),
              ),
            ],
          ),
          GoRoute(
            path: 'crecimiento',
            builder: (_, state) => GrowthPage(personId: state.pathParameters['pid']!),
          ),
          GoRoute(
            path: 'registros/:tipo',
            builder: (_, state) => RecordsPage(
              personId: state.pathParameters['pid']!,
              type: RecordType.values.byName(state.pathParameters['tipo']!),
            ),
            routes: [
              GoRoute(
                path: 'nuevo',
                builder: (_, state) {
                  final extra = state.extra is Map ? state.extra! as Map : const {};
                  return RecordFormPage(
                    personId: state.pathParameters['pid']!,
                    type: RecordType.values.byName(state.pathParameters['tipo']!),
                    prefill: (extra['prefill'] as Map?)?.cast<String, Object?>(),
                    proposalId: extra['proposalId'] as String?,
                    sourceDocId: extra['sourceDocId'] as String?,
                  );
                },
              ),
              GoRoute(
                path: ':recordId',
                builder: (_, state) => RecordFormPage(
                  personId: state.pathParameters['pid']!,
                  type: RecordType.values.byName(state.pathParameters['tipo']!),
                  recordId: state.pathParameters['recordId'],
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'documentos',
            builder: (_, state) => DocumentsPage(personId: state.pathParameters['pid']!),
            routes: [
              GoRoute(
                path: 'nuevo',
                builder: (_, state) => UploadDocumentPage(
                  personId: state.pathParameters['pid']!,
                  source: FileSource.values.asNameMap()[state.uri.queryParameters['fuente']] ?? FileSource.pdf,
                ),
              ),
              GoRoute(
                path: ':docId',
                builder: (_, state) => DocumentViewerPage(
                  personId: state.pathParameters['pid']!,
                  documentId: state.pathParameters['docId']!,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.loading,
        builder: (_, _) => const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
