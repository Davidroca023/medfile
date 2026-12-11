import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'admin/admin_app.dart';
import 'admin/web_auth_repository.dart';
import 'core/app_info.dart';
import 'core/design/font_license.dart';
import 'core/firebase_setup.dart';
import 'core/flavor.dart';
import 'features/auth/presentation/auth_providers.dart';

/// Portal de administración (Fase 5): app web aparte que comparte dominio, datos y diseño.
///
/// Local: `flutter run -d chrome -t lib/main_admin.dart`
/// Publicar: `flutter build web -t lib/main_admin.dart` y desplegar el sitio del portal.
/// App Check en web: `--dart-define=APP_CHECK_WEB_KEY=<clave de reCAPTCHA Enterprise>`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicense();
  final flavor = Flavor.fromName(const String.fromEnvironment('FLAVOR', defaultValue: 'dev'));
  String? setupError;
  var projectId = '';
  try {
    final app = await initFirebase(flavor);
    projectId = app.options.projectId;
    const appCheckKey = String.fromEnvironment('APP_CHECK_WEB_KEY');
    if (appCheckKey.isNotEmpty) {
      await FirebaseAppCheck.instance.activate(providerWeb: ReCaptchaEnterpriseProvider(appCheckKey));
    }
  } on UnsupportedError {
    // Falta registrar la app web en Firebase (flutterfire configure).
    setupError = 'web';
  }
  runApp(
    ProviderScope(
      overrides: [
        appInfoProvider.overrideWithValue(AppInfo(flavor: flavor, firebaseProjectId: projectId)),
        authRepositoryProvider.overrideWith((ref) => WebAuthRepository()),
      ],
      child: setupError == null ? const AdminApp() : const AdminSetupMissingApp(),
    ),
  );
}
