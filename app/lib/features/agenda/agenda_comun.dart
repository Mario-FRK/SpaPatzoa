import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../servicios/modelos_servicio.dart';
import 'modelos_reserva.dart';

/// Cómo se ve la agenda: por día (una columna por cabina), por semana o por mes.
enum VistaAgenda {
  dia('Día', Icons.view_day_outlined),
  semana('Semana', Icons.view_week_outlined),
  mes('Mes', Icons.calendar_view_month_outlined);

  const VistaAgenda(this.etiqueta, this.icono);
  final String etiqueta;
  final IconData icono;
}

/// Una pieza que se dibuja en la agenda: una partida con su reserva o, en una sesión grupal de
/// temazcal, varias reservas que comparten la misma partida (mismo servicio y hora de inicio).
class PiezaAgenda {
  /// [partidasDeReservas] va en paralelo a [reservas]: la partida que cada reserva aporta a esta
  /// pieza (una reserva puede tener varias partidas, y aquí solo cuenta la de esta sesión).
  PiezaAgenda(this.partida, this.reservas, [List<Partida>? partidasDeReservas])
    : partidasDeReservas = partidasDeReservas ?? [partida];

  final Partida partida;
  final List<Reserva> reservas;
  final List<Partida> partidasDeReservas;

  bool get esSesion => partida.grupal && partida.lugar == Lugar.temazcal;

  /// Personas en total: la suma de las de todas las reservas de la sesión.
  int get personas => partidasDeReservas.fold<int>(0, (a, p) => a + p.personas);
}

/// Junta en una sola pieza las reservas que son de la misma sesión grupal; el resto queda tal cual.
List<PiezaAgenda> agruparPiezas(Iterable<(Reserva, Partida)> items) {
  final piezas = <PiezaAgenda>[];
  for (final (r, p) in items) {
    if (p.grupal) {
      final existente = piezas
          .where((x) => x.partida.grupal && x.partida.servicioId == p.servicioId && x.partida.inicio == p.inicio)
          .firstOrNull;
      if (existente != null) {
        existente.reservas.add(r);
        existente.partidasDeReservas.add(p);
        continue;
      }
    }
    piezas.add(PiezaAgenda(p, [r], [p]));
  }
  return piezas;
}

/// Color de una reserva según su estado: más fuerte = más avanzada. Además del color, cada
/// estado lleva siempre su ícono y su nombre: el color solo nunca basta.
({Color relleno, Color borde, Color texto}) estiloDeEstado(BuildContext context, EstadoReserva estado) {
  final scheme = Theme.of(context).colorScheme;
  return switch (estado) {
    EstadoReserva.programada => (
      relleno: Tokens.accent.withValues(alpha: 0.10),
      borde: Tokens.accent.withValues(alpha: 0.5),
      texto: scheme.onSurface,
    ),
    EstadoReserva.confirmada => (
      relleno: Tokens.accent.withValues(alpha: 0.25),
      borde: Tokens.accent.withValues(alpha: 0.7),
      texto: scheme.onSurface,
    ),
    EstadoReserva.llego => (
      relleno: Tokens.accent.withValues(alpha: 0.45),
      borde: Tokens.accent,
      texto: scheme.onSurface,
    ),
    EstadoReserva.enServicio => (relleno: Tokens.accent, borde: Tokens.accent, texto: Tokens.onAccent),
    _ => (
      relleno: scheme.onSurfaceVariant.withValues(alpha: 0.14),
      borde: scheme.onSurfaceVariant.withValues(alpha: 0.4),
      texto: scheme.onSurfaceVariant,
    ),
  };
}

/// Una pieza con el carril que le toca. Si hay [carriles] reservas a la vez en esa franja, cada
/// una ocupa 1/[carriles] del ancho del día.
class PiezaEnCarril {
  const PiezaEnCarril(this.pieza, this.carril, this.carriles);
  final PiezaAgenda pieza;
  final int carril;
  final int carriles;
}

/// Reparte las piezas de UN día en carriles para que las que coinciden en el tiempo (en cabinas
/// distintas) se dibujen una al lado de la otra y no una encima de la otra.
///
/// Se forman grupos de piezas que se traslapan entre sí; dentro de cada grupo cada pieza toma el
/// primer carril libre. El ancho depende solo del grupo: una reserva sola ocupa todo el ancho
/// aunque a otra hora haya cuatro juntas.
List<PiezaEnCarril> repartirCarriles(List<PiezaAgenda> piezas, {int minimoMin = 30}) {
  DateTime fin(PiezaAgenda p) {
    final minimo = p.partida.inicio.add(Duration(minutes: minimoMin));
    return p.partida.fin.isAfter(minimo) ? p.partida.fin : minimo;
  }

  final ordenadas = [...piezas]..sort((a, b) => a.partida.inicio.compareTo(b.partida.inicio));
  final resultado = <PiezaEnCarril>[];

  var grupo = <(PiezaAgenda, int)>[];
  var finesDeCarril = <DateTime>[];
  DateTime? finDelGrupo;

  void cerrar() {
    for (final (p, c) in grupo) {
      resultado.add(PiezaEnCarril(p, c, finesDeCarril.length));
    }
    grupo = [];
    finesDeCarril = [];
    finDelGrupo = null;
  }

  for (final p in ordenadas) {
    final inicio = p.partida.inicio;
    if (finDelGrupo != null && !inicio.isBefore(finDelGrupo!)) cerrar();
    var carril = finesDeCarril.indexWhere((f) => !inicio.isBefore(f));
    if (carril < 0) {
      finesDeCarril.add(fin(p));
      carril = finesDeCarril.length - 1;
    } else {
      finesDeCarril[carril] = fin(p);
    }
    grupo.add((p, carril));
    final f = fin(p);
    if (finDelGrupo == null || f.isAfter(finDelGrupo!)) finDelGrupo = f;
  }
  cerrar();
  return resultado;
}
