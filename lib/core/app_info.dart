import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'flavor.dart';

/// Datos del ambiente en que corre la app. Se fija en main() con un override.
class AppInfo {
  const AppInfo({required this.flavor, required this.firebaseProjectId});

  final Flavor flavor;
  final String firebaseProjectId;
}

final appInfoProvider = Provider<AppInfo>(
  (ref) => throw UnimplementedError('appInfoProvider se define en main()'),
);
