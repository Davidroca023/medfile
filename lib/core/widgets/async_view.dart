import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Muestra un [AsyncValue] con los mismos estados en toda la app (Fase 2.3):
/// cargando, error (mensaje en español y "Reintentar" si se da [onRetry]), vacío y datos.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.data,
    required this.errorMessage,
    this.errorMessageFor,
    this.onRetry,
    this.isEmpty,
    this.emptyMessage,
    this.empty,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;

  /// Mensaje si falla la carga.
  final String errorMessage;

  /// Para pantallas internas que quieren mostrar el tipo de error (p. ej. administración).
  final String Function(Object error)? errorMessageFor;

  /// Si se da, el error muestra el botón "Reintentar".
  final VoidCallback? onRetry;

  /// Si se da y devuelve true, se muestra el estado vacío ([empty] o [emptyMessage]).
  final bool Function(T data)? isEmpty;
  final String? emptyMessage;
  final Widget Function()? empty;

  static Widget message(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center),
        ),
      );

  @override
  Widget build(BuildContext context) => value.when(
        loading: () => Center(
          child: Semantics(label: 'Cargando', child: const CircularProgressIndicator()),
        ),
        error: (e, _) {
          final text = errorMessageFor?.call(e) ?? errorMessage;
          if (onRetry == null) return Semantics(liveRegion: true, child: message(text));
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Semantics(
                liveRegion: true,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(text, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar'),
                  ),
                ]),
              ),
            ),
          );
        },
        data: (d) {
          if (isEmpty?.call(d) ?? false) {
            if (empty != null) return empty!();
            if (emptyMessage != null) return message(emptyMessage!);
          }
          return data(d);
        },
      );
}
