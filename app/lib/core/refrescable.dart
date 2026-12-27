import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Listas que se pueden volver a leer "en silencio": la pantalla sigue mostrando lo que tiene y solo
/// cambia cuando llega lo nuevo. Así otra recepcionista ve las reservas ajenas sin recargar.
mixin Refrescable<T> on AsyncNotifier<T> {
  Future<T> leer();

  /// Si falla, se conserva lo anterior y el error sube a quien llamó (para avisar "sin conexión").
  Future<void> refrescar() async {
    final antes = state;
    final nuevo = await leer();
    // Si mientras tanto alguien guardó algo, esa versión es más nueva que la que se acaba de leer.
    if (identical(state, antes)) state = AsyncData(nuevo);
  }
}
