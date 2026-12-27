import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import '../features/agenda/reservas_repository.dart';
import '../features/auth/auth_repository.dart';
import '../features/cabinas/cabinas.dart';
import '../features/clientes/clientes.dart';
import '../features/masajistas/personal.dart';
import '../features/pagos/movimientos.dart';
import '../features/servicios/servicios_repository.dart';
import '../features/usuarios/usuarios.dart';

// Un solo lugar con la lista de datos de la app: si nace un módulo, se agrega aquí y queda
// cubierto por la carga, el aviso de error, el refresco y la limpieza al cambiar de cuenta.

List<AsyncValue<Object>> vigilarDatos(WidgetRef ref) => [
  ref.watch(serviciosProvider),
  ref.watch(cabinasProvider),
  ref.watch(personalProvider),
  ref.watch(clientesProvider),
  ref.watch(reservasProvider),
  ref.watch(movimientosProvider),
];

/// Tira lo leído y vuelve a pedirlo (al entrar otra persona, o al reintentar tras un fallo).
void recargarDatos(void Function(ProviderOrFamily) invalidar) {
  for (final p in <ProviderOrFamily>[
    serviciosProvider,
    cabinasProvider,
    personalProvider,
    clientesProvider,
    reservasProvider,
    movimientosProvider,
    usuariosProvider,
  ]) {
    invalidar(p);
  }
}

/// Quien entra lee sus propios datos: nada de lo que vio la cuenta anterior se le queda en memoria.
/// Vive en un proveedor, no en un widget, para no invalidar a media construcción de la pantalla.
final limpiezaPorCuentaProvider = Provider<void>((ref) {
  ref.listen(sesionProvider, (antes, ahora) {
    if (ahora == null || antes?.id == ahora.id) return;
    recargarDatos(ref.invalidate);
    // Se vuelven a pedir aquí mismo: si la primera lectura ocurriera al dibujar, los datos calculados
    // que dependen de ellos (estado de cobro) intentarían redibujar a media construcción.
    ref.read(serviciosProvider);
    ref.read(cabinasProvider);
    ref.read(personalProvider);
    ref.read(clientesProvider);
    ref.read(reservasProvider);
    ref.read(movimientosProvider);
  });
});

/// Vuelve a leer todo sin parpadeos. Lanza si algo no se pudo leer.
Future<void> refrescarDatos(WidgetRef ref) => Future.wait([
  ref.read(serviciosProvider.notifier).refrescar(),
  ref.read(cabinasProvider.notifier).refrescar(),
  ref.read(personalProvider.notifier).refrescar(),
  ref.read(clientesProvider.notifier).refrescar(),
  ref.read(reservasProvider.notifier).refrescar(),
  ref.read(movimientosProvider.notifier).refrescar(),
]);
