import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_info.dart';
import 'core/app_protection.dart';
import 'core/design/font_license.dart';
import 'core/design/theme.dart';
import 'core/firebase_setup.dart';
import 'core/flavor.dart';
import 'core/router.dart';
import 'features/auth/presentation/auth_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicense();
  final flavor = Flavor.current;
  final firebaseApp = await initFirebase(flavor);
  await activateAppCheck(flavor);
  setUpCrashReporting();
  runApp(ProviderScope(
    overrides: [
      appInfoProvider.overrideWithValue(AppInfo(
        flavor: flavor,
        firebaseProjectId: firebaseApp.options.projectId,
      )),
    ],
    child: const MedFileApp(),
  ));
}

class MedFileApp extends ConsumerStatefulWidget {
  const MedFileApp({super.key});

  @override
  ConsumerState<MedFileApp> createState() => _MedFileAppState();
}

class _MedFileAppState extends ConsumerState<MedFileApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Bloqueo por inactividad (D14): el tiempo en segundo plano cuenta como inactividad.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(appLockProvider.notifier).onResume(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(appInfoProvider);
    return MaterialApp.router(
      title: info.flavor.appTitle,
      debugShowCheckedModeBanner: false,
      // Tema MyHealth (Fase 3): claro u oscuro según el teléfono.
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      // Español de Colombia: calendario, diálogos y textos del sistema.
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      // Cualquier toque o desplazamiento cuenta como actividad.
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => ref.read(appLockProvider.notifier).registerActivity(),
        child: child,
      ),
    );
  }
}
