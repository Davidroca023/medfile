import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Registra la licencia OFL de Plus Jakarta Sans para que aparezca en la pantalla de
/// licencias de la app, como pide la licencia de la fuente.
void registerFontLicense() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Plus Jakarta Sans'], text);
  });
}
