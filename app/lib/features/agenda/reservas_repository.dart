import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/refrescable.dart';

import '../cabinas/cabinas.dart';
import '../clientes/clientes.dart';
import '../masajistas/personal.dart';
import '../servicios/modelos_servicio.dart';
import '../servicios/servicios_repository.dart';
import 'modelos_reserva.dart';
import 'motor_reservas.dart';

/// La reserva choca con algo (cabina, masajista o temazcal). Lleva TODOS los conflictos duros,
/// no solo el primero, para poder mostrarlos juntos.
class ReservaConConflicto implements Exception {
  const ReservaConConflicto(this.conflictos);
  final List<Conflicto> conflictos;
  @override
  String toString() => conflictos.map((c) => c.mensaje).join('\n');
}

/// Contrato de las reservas. La app solo conoce esta interfaz.
abstract class ReservasRepository {
  Future<List<Reserva>> listar();

  /// Crea o actualiza (por `id`). Hace cumplir las reglas: sin empalmes, estados válidos y
  /// motivo al cancelar. Cuando exista Supabase, esto lo harán restricciones de la base
  /// (como `citas_sin_traslape_*` de MedicApp) y no solo la app: así dos recepcionistas que
  /// reservan a la vez desde dos dispositivos no pueden pisarse.
  Future<void> guardar(Reserva reserva);
}

class ReservasRepositoryFalso implements ReservasRepository {
  ReservasRepositoryFalso({List<Reserva>? iniciales, Future<List<Reserva>> Function()? semilla})
    : _items = [...?iniciales],
      _semilla = semilla;

  final List<Reserva> _items;
  final Future<List<Reserva>> Function()? _semilla;

  /// La carga de la semilla, compartida: si dos partes de la app piden la lista al mismo tiempo
  /// durante el arranque, las dos esperan a LA MISMA carga. Con un simple "ya la usé" la segunda
  /// recibiría la lista vacía mientras la primera todavía estaba cargando.
  Future<void>? _sembrando;

  @override
  Future<List<Reserva>> listar() async {
    final s = _semilla;
    if (s != null) _sembrando ??= s().then(_items.addAll);
    await _sembrando;
    return List.unmodifiable(_items);
  }

  @override
  Future<void> guardar(Reserva reserva) async {
    await listar();
    final i = _items.indexWhere((x) => x.id == reserva.id);
    if (i >= 0) {
      final antes = _items[i];
      if (antes.estado.esFinal) {
        throw TransicionInvalida('La reserva ya está ${antes.estado.etiqueta.toLowerCase()} y no se modifica');
      }
      if (reserva.estado != antes.estado) {
        // Se vuelve a pasar por conEstado para que la regla viva en un solo lugar.
        antes.conEstado(reserva.estado, motivo: reserva.motivoCancelacion);
      }
    }

    if (reserva.estado.ocupa) {
      final otras = _items.where((x) => x.id != reserva.id && x.estado.ocupa).expand((x) => x.partidas).toList();
      final duros = <Conflicto>[];
      // Solo se revisa lo que cambió (o es nuevo): confirmar o marcar "llegó" no debe volver a juzgar
      // una reserva que ya estaba guardada. Mismo criterio que MedicApp: se valida al crear o mover.
      final anteriores = {for (final p in i >= 0 ? _items[i].partidas : const <Partida>[]) p.id: p};
      for (final p in reserva.partidas.where((p) => !_igualEnLoQueOcupa(anteriores[p.id], p))) {
        // Las demás partidas de la MISMA reserva también cuentan (un facial no puede empalmarse con su masaje).
        duros.addAll(validarPartida(p, otras, hermanas: reserva.partidas).where((c) => c.esDuro));
      }
      if (duros.isNotEmpty) throw ReservaConConflicto(duros);
    }

    i < 0 ? _items.add(reserva) : _items[i] = reserva;
  }
}

/// ¿La partida sigue ocupando lo mismo que antes? (hora, cabinas, personas y masajistas)
bool _igualEnLoQueOcupa(Partida? antes, Partida ahora) {
  if (antes == null) return false;
  bool mismas(List<String> a, List<String> b) => a.length == b.length && a.every(b.contains);
  return antes.inicio == ahora.inicio &&
      antes.personas == ahora.personas &&
      mismas(antes.cabinaIds, ahora.cabinaIds) &&
      mismas(antes.personalIds, ahora.personalIds);
}

/// Reservas de DEMOSTRACIÓN para el día de [hoy], armadas con los datos que ya existen.
/// Sirven para ver la agenda con vida; incluyen una pareja en dos cabinas, un servicio con
/// 2 masajistas, una reserva sin masajista asignada y una sesión de temazcal a medio llenar.
List<Reserva> reservasDemo({
  required DateTime hoy,
  required List<Servicio> servicios,
  required List<Cabina> cabinas,
  required List<Personal> personal,
  required List<Cliente> clientes,
}) {
  const uuid = Uuid();
  final reservas = <Reserva>[];

  T? buscar<T>(Iterable<T> xs, bool Function(T) f) {
    for (final x in xs) {
      if (f(x)) return x;
    }
    return null;
  }

  void agregar({
    required String servicio,
    required int hora,
    int minuto = 0,
    required String cliente,
    List<int> cabinasN = const [],
    List<String> equipo = const [],
    int personas = 1,
    EstadoReserva estado = EstadoReserva.programada,
  }) {
    final s = buscar(servicios, (x) => x.nombre == servicio);
    final cl = buscar(clientes, (x) => x.nombre == cliente);
    if (s == null || cl == null) return; // el catálogo cambió: se omite en vez de romper el arranque
    final cabIds = [for (final n in cabinasN) ?buscar(cabinas, (c) => c.nombre == 'Cabina $n')?.id];
    final perIds = [for (final n in equipo) ?buscar(personal, (p) => p.nombre == n)?.id];
    reservas.add(
      Reserva(
        id: uuid.v7(),
        clienteId: cl.id,
        creadaEn: hoy,
        creadaPor: 'Recepción',
        estado: estado,
        partidas: [
          Partida.deServicio(
            s,
            id: uuid.v7(),
            inicio: DateTime(hoy.year, hoy.month, hoy.day, hora, minuto),
            cabinaIds: cabIds,
            personalIds: perIds,
            personas: personas,
          ),
        ],
      ),
    );
  }

  agregar(servicio: 'Masaje Relajante', hora: 10, cliente: 'Lucía Hernández', cabinasN: [1], equipo: ['Ana Torres'], estado: EstadoReserva.confirmada);
  agregar(servicio: 'Masaje Tejido Profundo', hora: 12, cliente: 'Jorge Medina', cabinasN: [1], equipo: ['Beatriz Salgado']);
  agregar(servicio: 'Esencia en Pareja', hora: 10, minuto: 30, cliente: 'Sofía Ramírez', cabinasN: [2], equipo: ['Carmen Ruiz', 'Daniela Ortega'], personas: 2, estado: EstadoReserva.confirmada);
  agregar(servicio: 'Facial Profundo', hora: 14, cliente: 'Paola Díaz', cabinasN: [2]); // sin masajista asignada
  agregar(servicio: 'Masaje Sueco', hora: 11, cliente: 'Marco Aguilar', cabinasN: [3], equipo: ['Elena Vargas'], estado: EstadoReserva.llego);
  agregar(servicio: 'Danza 4 Manos', hora: 13, cliente: 'Ricardo Solís', cabinasN: [4], equipo: ['Ana Torres', 'Carmen Ruiz']);
  agregar(servicio: 'Corazón Espejo', hora: 15, cliente: 'Sofía Ramírez', cabinasN: [3, 4], equipo: ['Beatriz Salgado', 'Elena Vargas'], personas: 2);
  agregar(servicio: 'Temazcal comunitario', hora: 16, cliente: 'Paola Díaz', equipo: ['Fernando Cuevas'], personas: 3);
  agregar(servicio: 'Temazcal comunitario', hora: 16, cliente: 'Marco Aguilar', equipo: ['Fernando Cuevas'], personas: 2);
  return reservas;
}

final reservasRepositoryProvider = Provider<ReservasRepository>((ref) {
  final hoy = ref.read(ahoraProvider);
  return ReservasRepositoryFalso(
    semilla: () async => reservasDemo(
      hoy: hoy,
      servicios: await ref.read(serviciosRepositoryProvider).listar(),
      cabinas: await ref.read(cabinasRepositoryProvider).listar(),
      personal: await ref.read(personalRepositoryProvider).listar(),
      clientes: await ref.read(clientesRepositoryProvider).listar(),
    ),
  );
});

class ReservasNotifier extends AsyncNotifier<List<Reserva>> with Refrescable<List<Reserva>> {
  @override
  Future<List<Reserva>> build() => leer();

  @override
  Future<List<Reserva>> leer() => ref.read(reservasRepositoryProvider).listar();

  Future<void> guardar(Reserva reserva) async {
    final repo = ref.read(reservasRepositoryProvider);
    await repo.guardar(reserva);
    state = AsyncData(await repo.listar());
  }

  Future<void> cambiarEstado(Reserva reserva, EstadoReserva nuevo, {String motivo = ''}) =>
      guardar(reserva.conEstado(nuevo, motivo: motivo));
}

final reservasProvider = AsyncNotifierProvider<ReservasNotifier, List<Reserva>>(ReservasNotifier.new);
