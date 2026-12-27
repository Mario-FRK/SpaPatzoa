import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/refrescable.dart';

import '../agenda/modelos_reserva.dart';
import '../agenda/reservas_repository.dart';
import '../clientes/clientes.dart' show ahoraProvider;

/// Qué es un movimiento del libro de cobros.
enum TipoMovimiento {
  anticipo('Anticipo'),
  pago('Pago'),

  /// Dinero que se regresa al cliente (por ejemplo, al cancelar con anticipo). Lleva monto NEGATIVO.
  devolucion('Devolución'),

  /// Cancela un movimiento mal capturado con otro de signo contrario; el original no se toca.
  anulacion('Anulación');

  const TipoMovimiento(this.etiqueta);
  final String etiqueta;
}

enum FormaPago {
  efectivo('Efectivo'),
  tarjeta('Tarjeta'),
  transferencia('Transferencia'),
  otro('Otro');

  const FormaPago(this.etiqueta);
  final String etiqueta;
}

/// Una línea del libro de cobros de una reserva. El libro SOLO SE AGREGA: nada se edita ni se
/// borra; los errores se corrigen con una [TipoMovimiento.anulacion] que deja el rastro de
/// quién, cuándo y por qué. La app NO cobra: esto es solo el registro para el administrador.
class Movimiento {
  const Movimiento({
    required this.id,
    required this.reservaId,
    required this.tipo,
    required this.montoCentavos,
    required this.forma,
    required this.fecha,
    required this.registradoPor,
    this.nota = '',
    this.anulaId,
  });

  final String id;
  final String reservaId;
  final TipoMovimiento tipo;

  /// En centavos y CON SIGNO: positivo entra dinero (anticipo, pago); negativo sale (devolución)
  /// o cancela otro movimiento (anulación).
  final int montoCentavos;
  final FormaPago forma;
  final DateTime fecha;

  /// Quién lo capturó (nombre del usuario).
  final String registradoPor;

  /// Motivo (obligatorio en devoluciones y anulaciones) u observación.
  final String nota;

  /// En una anulación, el movimiento que cancela.
  final String? anulaId;
}

/// Cómo va el cobro de una reserva.
enum EstadoPago {
  sinPago('Sin pago'),
  anticipo('Anticipo'),
  pagado('Pagado');

  const EstadoPago(this.etiqueta);
  final String etiqueta;
}

/// Estado del cobro a partir de lo que se debe y lo que se ha recibido (neto de devoluciones y anulaciones).
EstadoPago estadoPago(int totalCentavos, int pagadoCentavos) {
  if (pagadoCentavos <= 0) return EstadoPago.sinPago;
  // Con total en cero (servicio "según valoración", aún sin cotizar) nada alcanza a estar "pagado".
  if (totalCentavos <= 0) return EstadoPago.anticipo;
  return pagadoCentavos >= totalCentavos ? EstadoPago.pagado : EstadoPago.anticipo;
}

/// Dinero neto recibido de una reserva: suma con signo de todos sus movimientos.
int pagadoNeto(Iterable<Movimiento> movimientos, String reservaId) =>
    movimientos.where((m) => m.reservaId == reservaId).fold<int>(0, (a, m) => a + m.montoCentavos);

/// ¿Este movimiento ya fue anulado por otro?
bool estaAnulado(Iterable<Movimiento> delaReserva, Movimiento m) => delaReserva.any((x) => x.anulaId == m.id);

/// El movimiento no cumple las reglas del libro. El mensaje se muestra tal cual.
class MovimientoInvalido implements Exception {
  const MovimientoInvalido(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}

/// Revisa un movimiento NUEVO contra lo ya registrado de su reserva. Devuelve el motivo del
/// rechazo, o null si es válido. Es una función pura para que las reglas se prueben sin pantallas
/// y para que la base de datos las repita igual cuando exista.
String? validarMovimiento(Movimiento nuevo, {required int totalCentavos, required List<Movimiento> delaReserva}) {
  final neto = delaReserva.fold<int>(0, (a, m) => a + m.montoCentavos);
  String pesos(int c) => '\$${(c / 100).toStringAsFixed(c % 100 == 0 ? 0 : 2)}';

  switch (nuevo.tipo) {
    case TipoMovimiento.anticipo || TipoMovimiento.pago:
      if (nuevo.montoCentavos <= 0) return 'El monto debe ser mayor a cero';
      // No se cobra de más. Con total en cero (precio por cotizar) no hay tope todavía.
      if (totalCentavos > 0 && neto + nuevo.montoCentavos > totalCentavos) {
        return 'Excede el saldo: solo faltan ${pesos(totalCentavos - neto)}';
      }
    case TipoMovimiento.devolucion:
      if (nuevo.montoCentavos >= 0) return 'Una devolución lleva monto negativo';
      if (nuevo.nota.trim().isEmpty) return 'Escribe el motivo de la devolución';
      if (-nuevo.montoCentavos > neto) return 'No se puede devolver más de lo recibido (${pesos(neto)})';
    case TipoMovimiento.anulacion:
      final original = delaReserva.where((m) => m.id == nuevo.anulaId).firstOrNull;
      if (original == null) return 'No se encontró el movimiento que se quiere anular';
      if (original.tipo != TipoMovimiento.anticipo && original.tipo != TipoMovimiento.pago) {
        return 'Solo se pueden anular anticipos y pagos';
      }
      if (estaAnulado(delaReserva, original)) return 'Ese movimiento ya fue anulado';
      if (nuevo.montoCentavos != -original.montoCentavos) return 'La anulación debe ser por el mismo monto';
      if (nuevo.nota.trim().isEmpty) return 'Escribe el motivo de la anulación';
      // Si ya se devolvió parte de ese dinero, anularlo dejaría el saldo en negativo.
      if (neto + nuevo.montoCentavos < 0) return 'Ya se devolvió parte de ese dinero: primero hay que revisar la devolución';
  }
  return null;
}

abstract class MovimientosRepository {
  Future<List<Movimiento>> listar();

  /// Agrega una línea al libro. Lanza [MovimientoInvalido] si rompe alguna regla.
  /// [totalCentavos] es lo que cuesta la reserva en este momento.
  Future<void> registrar(Movimiento movimiento, {required int totalCentavos});
}

class MovimientosRepositoryFalso implements MovimientosRepository {
  MovimientosRepositoryFalso({List<Movimiento>? iniciales, Future<List<Movimiento>> Function()? semilla})
    : _items = [...?iniciales],
      _semilla = semilla;

  final List<Movimiento> _items;
  final Future<List<Movimiento>> Function()? _semilla;

  /// La carga de la semilla, compartida entre quienes pidan la lista a la vez (ver ReservasRepositoryFalso).
  Future<void>? _sembrando;

  @override
  Future<List<Movimiento>> listar() async {
    final s = _semilla;
    if (s != null) _sembrando ??= s().then(_items.addAll);
    await _sembrando;
    return List.unmodifiable(_items);
  }

  @override
  Future<void> registrar(Movimiento movimiento, {required int totalCentavos}) async {
    await listar();
    if (_items.any((m) => m.id == movimiento.id)) throw const MovimientoInvalido('Ese movimiento ya existe');
    final error = validarMovimiento(
      movimiento,
      totalCentavos: totalCentavos,
      delaReserva: _items.where((m) => m.reservaId == movimiento.reservaId).toList(),
    );
    if (error != null) throw MovimientoInvalido(error);
    _items.add(movimiento);
  }
}

/// Cobros de DEMOSTRACIÓN para las reservas de demostración de hoy: una con anticipo, una pagada
/// completa, una con anticipo en una reserva de dos masajistas, y el resto sin pago.
List<Movimiento> movimientosDemo({required DateTime hoy, required List<Reserva> reservas}) {
  const uuid = Uuid();
  final lista = <Movimiento>[];

  void agregar(String servicio, TipoMovimiento tipo, int pesos, FormaPago forma, {bool completo = false}) {
    final r = reservas.where((x) => x.partidas.first.servicioNombre == servicio).firstOrNull;
    if (r == null) return; // el catálogo cambió: se omite en vez de romper el arranque
    lista.add(
      Movimiento(
        id: uuid.v7(),
        reservaId: r.id,
        tipo: tipo,
        montoCentavos: completo ? r.totalCentavos : pesos * 100,
        forma: forma,
        fecha: hoy,
        registradoPor: 'Recepción',
      ),
    );
  }

  agregar('Masaje Relajante', TipoMovimiento.anticipo, 300, FormaPago.efectivo);
  agregar('Esencia en Pareja', TipoMovimiento.pago, 0, FormaPago.transferencia, completo: true);
  agregar('Danza 4 Manos', TipoMovimiento.anticipo, 500, FormaPago.tarjeta);
  agregar('Corazón Espejo', TipoMovimiento.anticipo, 500, FormaPago.transferencia);
  return lista;
}

final movimientosRepositoryProvider = Provider<MovimientosRepository>((ref) {
  final hoy = ref.read(ahoraProvider);
  return MovimientosRepositoryFalso(
    semilla: () async => movimientosDemo(hoy: hoy, reservas: await ref.read(reservasRepositoryProvider).listar()),
  );
});

class MovimientosNotifier extends AsyncNotifier<List<Movimiento>> with Refrescable<List<Movimiento>> {
  @override
  Future<List<Movimiento>> build() => leer();

  @override
  Future<List<Movimiento>> leer() => ref.read(movimientosRepositoryProvider).listar();

  Future<void> registrar(Movimiento movimiento, {required int totalCentavos}) async {
    final repo = ref.read(movimientosRepositoryProvider);
    await repo.registrar(movimiento, totalCentavos: totalCentavos);
    state = AsyncData(await repo.listar());
  }
}

final movimientosProvider = AsyncNotifierProvider<MovimientosNotifier, List<Movimiento>>(MovimientosNotifier.new);

/// Estado de cobro de cada reserva, para marcarlo en la agenda sin que cada pieza recalcule.
final estadoPagoPorReservaProvider = Provider<Map<String, EstadoPago>>((ref) {
  final movs = ref.watch(movimientosProvider).value ?? const <Movimiento>[];
  final reservas = ref.watch(reservasProvider).value ?? const <Reserva>[];
  return {for (final r in reservas) r.id: estadoPago(r.totalCentavos, pagadoNeto(movs, r.id))};
});
