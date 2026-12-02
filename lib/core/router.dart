import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/presentation/auth_providers.dart';
import '../features/auth/presentation/sign_in_page.dart';
import '../features/auth/presentation/unlock_page.dart';
import '../features/home/presentation/home_page.dart';

abstract final class Routes {
  static const signIn = '/login';
  static const unlock = '/desbloquear';
  static const home = '/';
  static const loading = '/cargando';
}

/// Decide a dónde ir según la sesión y el bloqueo. Devuelve null si se queda.
/// Mientras se conoce el estado de la sesión, espera en una pantalla de carga.
String? resolveRedirect({
  required String location,
  required bool authKnown,
  required bool signedIn,
  required bool locked,
}) {
  final String target;
  if (!authKnown) {
    target = Routes.loading;
  } else if (!signedIn) {
    target = Routes.signIn;
  } else if (locked) {
    target = Routes.unlock;
  } else {
    return location == Routes.home ? null : Routes.home;
  }
  return location == target ? null : target;
}

final routerProvider = Provider<GoRouter>((ref) {
  // Avisa al router cuando cambia la sesión o el bloqueo.
  final refresh = ValueNotifier<int>(0);
  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.listen(appLockProvider, (_, _) => refresh.value++);

  final router = GoRouter(
    initialLocation: Routes.loading,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      return resolveRedirect(
        location: state.matchedLocation,
        authKnown: auth.hasValue,
        signedIn: auth.value != null,
        locked: ref.read(appLockProvider),
      );
    },
    routes: [
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInPage()),
      GoRoute(path: Routes.unlock, builder: (_, _) => const UnlockPage()),
      GoRoute(path: Routes.home, builder: (_, _) => const HomePage()),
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
