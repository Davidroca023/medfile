import 'package:material_ui/material_ui.dart';

import 'core/flavor.dart';

void main() {
  runApp(MedFileApp(flavor: Flavor.current));
}

class MedFileApp extends StatelessWidget {
  const MedFileApp({super.key, required this.flavor});

  final Flavor flavor;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: flavor.appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: FlavorCheckPage(flavor: flavor),
    );
  }
}

/// Pantalla temporal de la Fase 0: confirma qué flavor está corriendo.
class FlavorCheckPage extends StatelessWidget {
  const FlavorCheckPage({super.key, required this.flavor});

  final Flavor flavor;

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
          ],
        ),
      ),
    );
  }
}
