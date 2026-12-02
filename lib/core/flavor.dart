import 'package:flutter/services.dart' show appFlavor;

/// Ambiente en el que corre la app. Lo define el flavor de Android
/// (`flutter run --flavor dev|prod`).
enum Flavor {
  dev,
  prod;

  /// Flavor actual. Sin flavor (p. ej. en tests) se asume [Flavor.dev],
  /// para no tocar nunca producción por accidente.
  static Flavor get current => fromName(appFlavor);

  static Flavor fromName(String? name) =>
      name == 'prod' ? Flavor.prod : Flavor.dev;

  /// Página web (Firebase Hosting) donde el médico abre los enlaces temporales.
  String get shareBaseUrl => switch (this) {
        Flavor.dev => 'https://medfile-dev.web.app',
        Flavor.prod => 'https://medfile-prod.web.app',
      };

  /// Nombre visible de la app en este ambiente.
  String get appTitle => switch (this) {
        Flavor.dev => 'MedFile Dev',
        Flavor.prod => 'MedFile',
      };
}
