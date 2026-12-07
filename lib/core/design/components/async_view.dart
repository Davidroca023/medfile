import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'error_state.dart';
import 'loading_state.dart';

/// Muestra un [AsyncValue] con los mismos estados en toda la app (Fase 2.3):
/// cargando, error (mensaje en español y "Reintentar" si se da [onRetry]), vacío y datos.
/// Desde la Fase 3.2 dibuja [LoadingState] y [ErrorState] del sistema de diseño.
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
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  @override
  Widget build(BuildContext context) => value.when(
    loading: () => const LoadingState(),
    error: (e, _) => ErrorState(message: errorMessageFor?.call(e) ?? errorMessage, onRetry: onRetry),
    data: (d) {
      if (isEmpty?.call(d) ?? false) {
        if (empty != null) return empty!();
        if (emptyMessage != null) return message(emptyMessage!);
      }
      return data(d);
    },
  );
}
