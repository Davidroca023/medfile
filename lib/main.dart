import 'package:material_ui/material_ui.dart';

import 'core/firebase_setup.dart';
import 'core/flavor.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final flavor = Flavor.current;
  final firebaseApp = await initFirebase(flavor);
  runApp(MedFileApp(
    flavor: flavor,
    firebaseProjectId: firebaseApp.options.projectId,
  ));
}

class MedFileApp extends StatelessWidget {
  const MedFileApp({
    super.key,
    required this.flavor,
    required this.firebaseProjectId,
  });

  final Flavor flavor;
  final String firebaseProjectId;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: flavor.appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: FlavorCheckPage(
        flavor: flavor,
        firebaseProjectId: firebaseProjectId,
      ),
    );
  }
}

/// Pantalla temporal de la Fase 0: confirma el flavor y el proyecto Firebase.
class FlavorCheckPage extends StatelessWidget {
  const FlavorCheckPage({
    super.key,
    required this.flavor,
    required this.firebaseProjectId,
  });

  final Flavor flavor;
  final String firebaseProjectId;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(flavor.appTitle)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(flavor.appTitle, style: textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text('Ambiente: ${flavor.name}', style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Firebase: $firebaseProjectId',
                style: textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}
