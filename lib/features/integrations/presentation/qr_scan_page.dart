import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../domain/software_access.dart';
import '../../../core/design/tokens.dart';

/// Lee el QR que muestra el software del consultorio (D26). La cámara se usa en vivo: no se guarda
/// ninguna imagen. Devuelve el código normalizado (BCDF-GHJK) o null si la persona cancela.
class QrScanPage extends StatefulWidget {
  const QrScanPage({super.key});

  @override
  State<QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<QrScanPage> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;
  String? _hint;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final code = normalizeSoftwareCode(b.rawValue ?? '');
      if (code != null) {
        _done = true;
        Navigator.pop(context, code);
        return;
      }
    }
    if (_hint == null) setState(() => _hint = 'Ese QR no es un código de MedFile. Apunta al que muestra el consultorio.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Escanear código')),
        body: Stack(children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'MedFile no tiene permiso para usar la cámara. Actívalo en Ajustes o escribe el código.'
                      : 'No se pudo abrir la cámara. Escribe el código a mano.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              // Franja sobre la imagen de la cámara: superficie inversa del tema, legible sobre cualquier fondo.
              color: Theme.of(context).colorScheme.inverseSurface.withValues(alpha: 0.85),
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                _hint ?? 'Apunta al código QR que muestra la pantalla del consultorio.',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.onInverseSurface),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ]),
      );
}
