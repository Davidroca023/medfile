import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_info.dart';
import 'core/firebase_setup.dart';
import 'core/flavor.dart';
import 'core/router.dart';
import 'features/auth/presentation/auth_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final flavor = Flavor.current;
  final firebaseApp = await initFirebase(flavor);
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
    // Al pasar a segundo plano la app se bloquea (arquitectura §6).
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(appLockProvider.notifier).lockOnBackground(),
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
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal)),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
