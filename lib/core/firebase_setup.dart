import 'package:firebase_core/firebase_core.dart';

import '../firebase_options_dev.dart' as dev;
import '../firebase_options_prod.dart' as prod;
import 'flavor.dart';

/// Configuración de Firebase del proyecto que corresponde a cada flavor:
/// dev → medfile-dev, prod → medfile-prod.
FirebaseOptions firebaseOptionsFor(Flavor flavor) => switch (flavor) {
      Flavor.dev => dev.DefaultFirebaseOptions.currentPlatform,
      Flavor.prod => prod.DefaultFirebaseOptions.currentPlatform,
    };

Future<FirebaseApp> initFirebase(Flavor flavor) =>
    Firebase.initializeApp(options: firebaseOptionsFor(flavor));
