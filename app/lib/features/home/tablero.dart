import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fechas.dart';
import '../agenda/agenda_comun.dart';
import '../agenda/modelos_reserva.dart';
import '../agenda/motor_reservas.dart';
import '../cabinas/cabinas.dart';
import '../clientes/clientes.dart';
import '../pagos/movimientos.dart';
import '../servicios/modelos_servicio.dart';

/// "Qué hora es ahora", como función para que las pruebas la fijen. En la app es el reloj real;
/// el tablero la consulta cada medio minuto para mantenerse al día sin recargar.
final relojProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Minutos como se dicen en voz alta: "45 min", "1 h", "2 h 30 min".
String etiquetaDuracion(int minutos) {
  if (minutos < 60) return '$minutos min';
  final h = minutos ~/ 60;
  final m = minutos % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

// ---------------------------------------------------------------------------------------------
// Cabinas y temazcal en este momento
// ---------------------------------------------------------------------------------------------

enum EstadoEspacio {
  libre('Libre'),
  ocupado('Ocupada'),

  /// El cliente ya salió pero la cabina aún no está lista.
  limpieza('En limpieza');

  const EstadoEspacio(this.etiqueta);
  final String etiqueta;
}

/// Cómo está una cabina (o el temazcal) en este instante.
class InfoEspacio {
  const InfoEspacio({
    required this.nombre,
    required this.esTemazcal,
    required this.estado,
    this.hasta,
    this.detalle,
    this.siguiente,
  });

  final String nombre;
  final bool esTemazcal;
  final EstadoEspacio estado;

  /// Hasta cuándo sigue así (fin del servicio, o fin de la limpieza).
  final DateTime? hasta;

  /// Qué la ocupa: "Masaje Relajante · Lucía Hernández".
  final String? detalle;

  /// La siguiente reserva de ese espacio hoy, si la hay.
  final DateTime? siguiente;
}

/// Estado de cada cabina activa y del temazcal a la hora [ahora]. La limpieza cuenta como cabina
/// no disponible, igual que en el motor de reservas.
List<InfoEspacio> infoEspacios({
  required DateTime ahora,
  required List<Cabina> cabinas,
  required Iterable<Reserva> reservas,
  required Map<String, String> nombresClientes,
}) {
  final vivas = [for (final r in reservas) if (r.estado.ocupa) for (final p in r.partidas) (r, p)];

  InfoEspacio de(String nombre, bool temazcal, bool Function(Partida) esDelEspacio) {
    final suyas = [for (final x in vivas) if (esDelEspacio(x.$2)) x];
    final ahoraMismo = suyas.where((x) => !ahora.isBefore(x.$2.inicio) && ahora.isBefore(x.$2.finOcupacion)).toList();
    final siguientes = suyas.where((x) => x.$2.inicio.isAfter(ahora) && mismoDia(x.$2.inicio, ahora)).map((x) => x.$2.inicio).toList()
      ..sort();
    final siguiente = siguientes.isEmpty ? null : siguientes.first;

    if (ahoraMismo.isEmpty) {
      return InfoEspacio(nombre: nombre, esTemazcal: temazcal, estado: EstadoEspacio.libre, siguiente: siguiente);
    }
    // Si hay dos (traslape de limpieza con la siguiente), manda la que ya empezó más tarde.
    ahoraMismo.sort((a, b) => b.$2.inicio.compareTo(a.$2.inicio));
    final (r, p) = ahoraMismo.first;
    final enServicio = ahora.isBefore(p.fin);
    final grupo = temazcal && p.grupal
        ? agruparPiezas([for (final x in ahoraMismo) if (x.$2.grupal && x.$2.servicioId == p.servicioId && x.$2.inicio == p.inicio) x])
        : null;
    final detalle = grupo != null && grupo.isNotEmpty
        ? '${p.servicioNombre} · ${grupo.first.personas} persona${grupo.first.personas == 1 ? '' : 's'}'
        : '${p.servicioNombre} · ${nombresClientes[r.clienteId] ?? 'Cliente'}';
    return InfoEspacio(
      nombre: nombre,
      esTemazcal: temazcal,
      estado: enServicio ? EstadoEspacio.ocupado : EstadoEspacio.limpieza,
      hasta: enServicio ? p.fin : p.finOcupacion,
      detalle: enServicio ? detalle : null,
      siguiente: siguiente,
    );
  }

  return [
    for (final c in cabinas) de(c.nombre, false, (p) => p.cabinaIds.contains(c.id)),
    de('Temazcal', true, (p) => p.lugar == Lugar.temazcal),
  ];
}

// ---------------------------------------------------------------------------------------------
// La cola del día
// ---------------------------------------------------------------------------------------------

enum FaseCola {
  enServicio('En servicio'),
  esperando('Esperando'),
  porLlegar('Por llegar');

  const FaseCola(this.etiqueta);
  final String etiqueta;
}

/// Una reserva de hoy que aún no termina, en la fase en que va.
class ItemCola {
  const ItemCola({
    required this.reserva,
    required this.partida,
    required this.fase,
    required this.minutos,
    this.masServicios = 0,
  });
  final Reserva reserva;

  /// El servicio que importa ahora: el primero si el cliente aún no llega; si ya está aquí, el que
  /// está en curso o el siguiente.
  final Partida partida;
  final FaseCola fase;

  /// Cuántos servicios MÁS tiene hoy en la misma visita (reservas encadenadas).
  final int masServicios;

  /// Minutos que faltan para su hora (negativo = ya pasó y el cliente no ha llegado).
  final int minutos;

  bool get retrasada => fase == FaseCola.porLlegar && minutos < 0;
}

/// La cola de hoy: quién está en servicio, quién llegó y espera, y quién falta por llegar,
/// cada grupo en orden de hora. Las atendidas, canceladas y las de "no asistió" ya no hacen cola.
List<ItemCola> colaDelDia(DateTime ahora, Iterable<Reserva> reservas) {
  final items = <ItemCola>[];
  for (final r in reservas) {
    final fase = switch (r.estado) {
      EstadoReserva.enServicio => FaseCola.enServicio,
      EstadoReserva.llego => FaseCola.esperando,
      EstadoReserva.programada || EstadoReserva.confirmada => FaseCola.porLlegar,
      _ => null,
    };
    if (fase == null) continue;
    // Una reserva ocupa UN lugar en la cola aunque tenga varios servicios seguidos.
    final deHoy = [for (final p in r.partidas) if (mismoDia(p.inicio, ahora)) p]..sort((a, b) => a.inicio.compareTo(b.inicio));
    if (deHoy.isEmpty) continue;
    final p = fase == FaseCola.porLlegar ? deHoy.first : deHoy.firstWhere((x) => x.fin.isAfter(ahora), orElse: () => deHoy.last);
    items.add(
      ItemCola(reserva: r, partida: p, fase: fase, minutos: p.inicio.difference(ahora).inMinutes, masServicios: deHoy.length - 1),
    );
  }
  items.sort((a, b) {
    final porFase = a.fase.index.compareTo(b.fase.index);
    return porFase != 0 ? porFase : a.partida.inicio.compareTo(b.partida.inicio);
  });
  return items;
}

// ---------------------------------------------------------------------------------------------
// Resumen del día
// ---------------------------------------------------------------------------------------------

class ResumenHoy {
  const ResumenHoy({
    this.reservas = 0,
    this.atendidas = 0,
    this.enServicio = 0,
    this.esperando = 0,
    this.porLlegar = 0,
    this.canceladas = 0,
    this.sinMasajista = 0,
    this.ocupacion = 0,
    this.conSaldo = 0,
    this.saldoCentavos = 0,
  });

  /// Reservas vivas del día (incluye las ya atendidas).
  final int reservas;
  final int atendidas;
  final int enServicio;
  final int esperando;
  final int porLlegar;

  /// Canceladas o "no asistió" de hoy: no cuentan como reservas, pero conviene verlas.
  final int canceladas;

  /// Reservas de hoy que aún necesitan masajista (menos de las mínimas asignadas) y no han terminado.
  final int sinMasajista;

  /// Qué tan llenas van las cabinas hoy, de 0 a 1.
  final double ocupacion;

  /// Reservas de hoy con dinero pendiente (incluye las ya atendidas que no han pagado todo).
  final int conSaldo;
  final int saldoCentavos;
}

ResumenHoy resumenDelDia({
  required DateTime dia,
  required Iterable<Reserva> reservas,
  required List<Movimiento> movimientos,
  required int cabinasActivas,
}) {
  final delDia = [for (final r in reservas) if (r.partidas.any((p) => mismoDia(p.inicio, dia))) r];
  final vivas = [for (final r in delDia) if (r.estado.ocupa) r];

  var conSaldo = 0;
  var saldo = 0;
  for (final r in vivas) {
    final pendiente = r.totalCentavos - pagadoNeto(movimientos, r.id);
    // Con el precio por cotizar (total en cero) no se puede hablar de saldo todavía.
    if (r.totalCentavos > 0 && pendiente > 0) {
      conSaldo++;
      saldo += pendiente;
    }
  }

  final minutos = vivas
      .expand((r) => r.partidas)
      .where((p) => mismoDia(p.inicio, dia) && p.lugar == Lugar.cabina)
      .fold<int>(0, (a, p) => a + p.duracionMin * (p.cabinaIds.isEmpty ? 1 : p.cabinaIds.length));
  final disponibles = cabinasActivas * (Horario.cierreMin - Horario.aperturaMin);

  int cuenta(EstadoReserva e) => vivas.where((r) => r.estado == e).length;
  return ResumenHoy(
    reservas: vivas.length,
    atendidas: cuenta(EstadoReserva.atendida),
    enServicio: cuenta(EstadoReserva.enServicio),
    esperando: cuenta(EstadoReserva.llego),
    porLlegar: cuenta(EstadoReserva.programada) + cuenta(EstadoReserva.confirmada),
    canceladas: delDia.length - vivas.length,
    sinMasajista: vivas
        .where((r) => !r.estado.esFinal && r.partidas.any((p) => p.personalIds.length < p.terapeutasMin))
        .length,
    ocupacion: disponibles <= 0 ? 0 : (minutos / disponibles).clamp(0.0, 1.0),
    conSaldo: conSaldo,
    saldoCentavos: saldo,
  );
}

// ---------------------------------------------------------------------------------------------
// Top de servicios
// ---------------------------------------------------------------------------------------------

class TopServicio {
  const TopServicio({required this.nombre, required this.reservas, required this.personas});
  final String nombre;
  final int reservas;
  final int personas;
}

/// Los servicios más reservados entre [desde] (incluido) y [hasta] (excluido). Cuenta reservas
/// vivas —atendidas o por atender—; las canceladas y las de "no asistió" no suman. Empata por
/// nombre para que el orden sea estable.
List<TopServicio> topServicios(Iterable<Reserva> reservas, {required DateTime desde, required DateTime hasta, int limite = 5}) {
  final cuenta = <String, (int, int)>{};
  for (final r in reservas) {
    if (!r.estado.ocupa) continue;
    for (final p in r.partidas) {
      if (p.inicio.isBefore(desde) || !p.inicio.isBefore(hasta)) continue;
      final antes = cuenta[p.servicioNombre] ?? (0, 0);
      cuenta[p.servicioNombre] = (antes.$1 + 1, antes.$2 + p.personas);
    }
  }
  final lista = [for (final e in cuenta.entries) TopServicio(nombre: e.key, reservas: e.value.$1, personas: e.value.$2)]
    ..sort((a, b) {
      final porCantidad = b.reservas.compareTo(a.reservas);
      return porCantidad != 0 ? porCantidad : a.nombre.compareTo(b.nombre);
    });
  return lista.take(limite).toList();
}

/// Clientes que cumplen años en [dia] (solo día y mes, sin año).
List<Cliente> cumpleanosDe(DateTime dia, Iterable<Cliente> clientes) => [
  for (final c in clientes)
    if (c.activo && c.cumpleDia == dia.day && c.cumpleMes == dia.month) c,
];
