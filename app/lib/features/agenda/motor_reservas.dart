import '../servicios/modelos_servicio.dart';
import 'modelos_reserva.dart';

/// Horario del negocio. Constantes a propósito: aún no hay pantalla de configuración, y así
/// el supuesto queda en un solo lugar a la vista (todos los días, 10:00 a 18:00).
abstract class Horario {
  static const aperturaMin = 10 * 60;
  static const cierreMin = 18 * 60;

  /// Un servicio puede terminar hasta estos minutos DESPUÉS del cierre, con doble confirmación
  /// (decisión de Mario). Más allá de eso, no se agenda.
  static const toleranciaCierreMin = 20;

  /// ISO: 1 = lunes ... 7 = domingo. Abre todos los días; si un día cierra (festivo, descanso), se quita de aquí
  /// y de la función horario_negocio() de la base (db/04_reservas.sql).
  static const diasAbiertos = {1, 2, 3, 4, 5, 6, 7};

  static int minutosDelDia(DateTime f) => f.hour * 60 + f.minute;
}

enum TipoConflicto {
  cabinaOcupada,
  sinCabina,
  masajistaOcupada,
  masajistasDeMas,

  /// Dos servicios de la MISMA reserva se traslapan en el tiempo: el cliente no puede estar en dos a la vez.
  clienteOcupado,
  temazcalOcupado,
  cupoTemazcal,

  /// Cerrado ese día, empieza antes de abrir o termina más tarde de lo que permite la tolerancia.
  fueraDeHorario,

  /// Termina pasado el cierre pero dentro de la tolerancia: se permite, con doble confirmación.
  pasaDelCierre,
}

/// Algo que impide una reserva (duro) o exige una doble confirmación para permitirla.
///
/// Los empalmes y el horario fuera de tolerancia son DUROS: no se guardan. Pasarse un poco del
/// cierre (hasta 20 min) es lo único que se acepta, y solo si la persona lo confirma dos veces.
class Conflicto {
  const Conflicto(this.tipo, this.mensaje);
  final TipoConflicto tipo;
  final String mensaje;

  bool get requiereDobleConfirmacion => tipo == TipoConflicto.pasaDelCierre;

  bool get esDuro => !requiereDobleConfirmacion;
}

bool _traslapa(DateTime a1, DateTime a2, DateTime b1, DateTime b2) => a1.isBefore(b2) && b1.isBefore(a2);

/// Dos reservas de una MISMA sesión grupal (mismo servicio, misma hora de inicio). Comparten
/// espacio y a quien la dirige, así que no cuentan como choque entre sí.
bool _mismaSesion(Partida a, Partida b) =>
    a.grupal && b.grupal && a.servicioId == b.servicioId && a.inicio == b.inicio;

String _hm(DateTime f) => '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';

/// Revisa una partida NUEVA (o movida) contra las [existentes]. Quien llama debe quitar de
/// [existentes] las partidas canceladas o sin asistencia, y la propia reserva si se está editando.
///
/// [hermanas] son las OTRAS partidas de la misma reserva (cuando el cliente toma varios servicios
/// seguidos). Con ellas no aplica la limpieza —el cliente se queda en su cabina—, pero sí una regla
/// propia: dos servicios de la misma reserva no pueden traslaparse en el tiempo.
///
/// [nombreCabina] y [nombrePersonal] solo sirven para que los mensajes digan "Cabina 2" y no un id.
List<Conflicto> validarPartida(
  Partida nueva,
  Iterable<Partida> existentes, {
  Iterable<Partida> hermanas = const [],
  String Function(String id)? nombreCabina,
  String Function(String id)? nombrePersonal,
  Set<int> diasAbiertos = Horario.diasAbiertos,
}) {
  final cab = nombreCabina ?? (id) => id;
  final per = nombrePersonal ?? (id) => id;
  final conflictos = <Conflicto>[];

  if (nueva.lugar == Lugar.cabina) {
    if (nueva.cabinaIds.isEmpty) {
      conflictos.add(const Conflicto(TipoConflicto.sinCabina, 'Falta elegir la cabina'));
    }
    // La cabina sigue ocupada durante la limpieza: se compara contra la ocupación completa de ambas partidas.
    for (final id in nueva.cabinaIds) {
      for (final o in existentes) {
        if (o.id == nueva.id || !o.cabinaIds.contains(id)) continue;
        if (_traslapa(nueva.inicio, nueva.finOcupacion, o.inicio, o.finOcupacion)) {
          conflictos.add(
            Conflicto(
              TipoConflicto.cabinaOcupada,
              '${cab(id)} está ocupada de ${_hm(o.inicio)} a ${_hm(o.finOcupacion)} (${o.servicioNombre}, con limpieza)',
            ),
          );
        }
      }
    }
  }

  // El cliente es uno solo: no puede estar en dos servicios a la vez, ni en la misma cabina ni en otra.
  for (final h in hermanas) {
    if (h.id == nueva.id) continue;
    if (_traslapa(nueva.inicio, nueva.fin, h.inicio, h.fin)) {
      conflictos.add(
        Conflicto(
          TipoConflicto.clienteOcupado,
          'El cliente ya tiene ${h.servicioNombre} de ${_hm(h.inicio)} a ${_hm(h.fin)}: no puede estar en dos servicios a la vez',
        ),
      );
    }
  }

  if (nueva.personalIds.length > nueva.terapeutasRequeridos) {
    conflictos.add(
      Conflicto(
        TipoConflicto.masajistasDeMas,
        '${nueva.servicioNombre} lleva ${nueva.terapeutasRequeridos} masajista${nueva.terapeutasRequeridos == 1 ? '' : 's'}',
      ),
    );
  }
  // A la masajista solo le cuenta el servicio, no la limpieza de la cabina.
  for (final id in nueva.personalIds) {
    for (final o in existentes) {
      if (o.id == nueva.id || !o.personalIds.contains(id) || _mismaSesion(nueva, o)) continue;
      if (_traslapa(nueva.inicio, nueva.fin, o.inicio, o.fin)) {
        conflictos.add(
          Conflicto(
            TipoConflicto.masajistaOcupada,
            '${per(id)} ya tiene ${o.servicioNombre} de ${_hm(o.inicio)} a ${_hm(o.fin)}',
          ),
        );
      }
    }
  }

  if (nueva.lugar == Lugar.temazcal) {
    // Se agrupan solo las sesiones grupales del mismo servicio que EMPIEZAN a la misma hora;
    // cualquier otro traslape con el temazcal es un choque.
    var enElGrupo = nueva.personas;
    for (final o in existentes) {
      if (o.id == nueva.id || o.lugar != Lugar.temazcal) continue;
      if (!_traslapa(nueva.inicio, nueva.finOcupacion, o.inicio, o.finOcupacion)) continue;
      if (_mismaSesion(nueva, o)) {
        enElGrupo += o.personas;
      } else {
        conflictos.add(
          Conflicto(
            TipoConflicto.temazcalOcupado,
            'El temazcal está ocupado de ${_hm(o.inicio)} a ${_hm(o.finOcupacion)} (${o.servicioNombre}, con limpieza)',
          ),
        );
      }
    }
    if (enElGrupo > nueva.capacidad) {
      final libres = nueva.capacidad - (enElGrupo - nueva.personas);
      conflictos.add(
        Conflicto(
          TipoConflicto.cupoTemazcal,
          libres <= 0
              ? 'La sesión de ${_hm(nueva.inicio)} ya está llena (${nueva.capacidad} lugares)'
              : 'Solo quedan $libres lugar${libres == 1 ? '' : 'es'} en la sesión de ${_hm(nueva.inicio)}',
        ),
      );
    }
  }

  // Horario: el servicio debe empezar a partir de la apertura y terminar a más tardar al cierre.
  // La limpieza puede pasarse sin problema. Si el servicio termina hasta 20 min después del
  // cierre se permite, pero con doble confirmación.
  final mismoDia = nueva.inicio.year == nueva.fin.year && nueva.inicio.month == nueva.fin.month && nueva.inicio.day == nueva.fin.day;
  if (!diasAbiertos.contains(nueva.inicio.weekday)) {
    conflictos.add(const Conflicto(TipoConflicto.fueraDeHorario, 'El spa está cerrado ese día'));
  } else if (!mismoDia || Horario.minutosDelDia(nueva.inicio) < Horario.aperturaMin) {
    conflictos.add(const Conflicto(TipoConflicto.fueraDeHorario, 'Antes del horario de atención (abre a las 10:00)'));
  } else {
    final exceso = Horario.minutosDelDia(nueva.fin) - Horario.cierreMin;
    if (exceso > Horario.toleranciaCierreMin) {
      conflictos.add(
        Conflicto(
          TipoConflicto.fueraDeHorario,
          'Terminaría a las ${_hm(nueva.fin)}: se pasa $exceso min del cierre (18:00) y solo se permiten ${Horario.toleranciaCierreMin}',
        ),
      );
    } else if (exceso > 0) {
      conflictos.add(
        Conflicto(
          TipoConflicto.pasaDelCierre,
          'Terminaría a las ${_hm(nueva.fin)}: se pasa $exceso min del cierre (18:00). Se permite hasta ${Horario.toleranciaCierreMin} min con doble confirmación.',
        ),
      );
    }
  }

  return conflictos;
}

/// Un momento del día en que el servicio cabe, y en qué cabinas.
class Hueco {
  const Hueco(this.inicio, this.cabinasLibres);
  final DateTime inicio;
  final List<String> cabinasLibres;
}

/// Horas del [dia] en que el [servicio] cabe sin chocar con nada, de [pasoMin] en [pasoMin].
/// Es solo una sugerencia: el cliente puede pedir cualquier hora, y [validarPartida] decide.
///
/// [cabinasNecesarias] es 2 cuando una pareja pide cabinas separadas.
List<Hueco> huecosDelDia(
  Servicio servicio,
  DateTime dia, {
  required List<String> cabinasActivas,
  required Iterable<Partida> existentes,
  int personas = 1,
  int cabinasNecesarias = 1,
  int pasoMin = 15,
  Set<int> diasAbiertos = Horario.diasAbiertos,
}) {
  final resultado = <Hueco>[];
  if (!diasAbiertos.contains(dia.weekday)) return resultado;
  final base = DateTime(dia.year, dia.month, dia.day);
  for (var m = Horario.aperturaMin; m + servicio.duracionMin <= Horario.cierreMin; m += pasoMin) {
    final inicio = base.add(Duration(minutes: m));
    if (servicio.lugar == Lugar.temazcal) {
      final candidata = Partida.deServicio(servicio, id: '_hueco', inicio: inicio, personas: personas);
      if (!validarPartida(candidata, existentes).any((c) => c.esDuro)) resultado.add(Hueco(inicio, const []));
      continue;
    }
    final libres = <String>[];
    for (final cab in cabinasActivas) {
      final candidata = Partida.deServicio(servicio, id: '_hueco', inicio: inicio, cabinaIds: [cab]);
      if (!validarPartida(candidata, existentes).any((c) => c.esDuro)) libres.add(cab);
    }
    if (libres.length >= cabinasNecesarias) resultado.add(Hueco(inicio, libres));
  }
  return resultado;
}
