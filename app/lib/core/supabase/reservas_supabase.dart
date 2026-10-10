import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/agenda/modelos_reserva.dart';
import '../../features/agenda/motor_reservas.dart';
import '../../features/agenda/reservas_repository.dart';
import '../../features/pagos/movimientos.dart';
import '../../features/servicios/modelos_servicio.dart';
import 'utiles.dart';

// Los nombres de columnas y funciones salen de db/04_reservas.sql y db/05_movimientos.sql.

/// Qué tipo de conflicto es cada "hint" que devuelve guardar_reserva().
const _conflictoPorHint = {
  'cabina_ocupada': TipoConflicto.cabinaOcupada,
  'empalme': TipoConflicto.cabinaOcupada,
  'sin_cabina': TipoConflicto.sinCabina,
  'cabinas_de_mas': TipoConflicto.sinCabina,
  'masajista_ocupada': TipoConflicto.masajistaOcupada,
  'masajistas_de_mas': TipoConflicto.masajistasDeMas,
  'cliente_ocupado': TipoConflicto.clienteOcupado,
  'temazcal_ocupado': TipoConflicto.temazcalOcupado,
  'cupo_temazcal': TipoConflicto.cupoTemazcal,
  'fuera_de_horario': TipoConflicto.fueraDeHorario,
};

/// Convierte un rechazo de la base en la excepción que la pantalla ya sabe mostrar.
Never _traducir(PostgrestException e) {
  if (e.code == 'P0001') {
    final tipo = _conflictoPorHint[e.hint];
    if (tipo != null) throw ReservaConConflicto([Conflicto(tipo, e.message)]);
    if (e.hint == 'estado_final' || e.hint == 'transicion' || e.hint == 'motivo') throw TransicionInvalida(e.message);
    throw Exception(e.message);
  }
  if (e.code == '42501') throw Exception('No tienes permiso para hacer esto');
  throw e;
}

const _columnasReserva =
    'id, cliente_id, estado, notas, motivo_cancelacion, creada_por, creada_en, '
    'partidas(id, servicio_id, servicio_nombre, inicio, duracion_min, limpieza_min, lugar, grupal, capacidad, '
    'terapeutas_requeridos, terapeutas_min, precio_centavos, personas, zonas, '
    'partida_cabinas(cabina_id), partida_personal(personal_id))';

class ReservasRepositorySupabase implements ReservasRepository {
  ReservasRepositorySupabase(this._c);
  final SupabaseClient _c;

  /// Lo último que se leyó, por id: sirve para saber si al guardar cambió el CONTENIDO (horas, cabinas...)
  /// o solo el estado, y no revalidar en la base lo que no se movió.
  final Map<String, Reserva> _vistas = {};

  @override
  Future<List<Reserva>> listar() async {
    final filas = await leerTodo(_c, 'reservas', _columnasReserva);
    final nombres = await nombresDePerfiles(_c);
    final reservas = [for (final f in filas) _aReserva(f, nombres)];
    _vistas
      ..clear()
      ..addEntries(reservas.map((r) => MapEntry(r.id, r)));
    return reservas;
  }

  Reserva _aReserva(Map<String, dynamic> f, Map<String, String> nombres) {
    final partidas = [
      for (final p in (f['partidas'] as List).cast<Map<String, dynamic>>())
        Partida(
          id: p['id'] as String,
          servicioId: p['servicio_id'] as String,
          servicioNombre: p['servicio_nombre'] as String,
          inicio: DateTime.parse(p['inicio'] as String).toLocal(),
          duracionMin: p['duracion_min'] as int,
          limpiezaMin: p['limpieza_min'] as int,
          lugar: deSnake(Lugar.values, p['lugar'] as String),
          grupal: p['grupal'] as bool,
          capacidad: p['capacidad'] as int,
          terapeutasRequeridos: p['terapeutas_requeridos'] as int,
          terapeutasMin: p['terapeutas_min'] as int,
          precioCentavos: p['precio_centavos'] as int,
          personas: p['personas'] as int,
          zonas: p['zonas'] as int?,
          cabinaIds: [for (final c in (p['partida_cabinas'] as List).cast<Map<String, dynamic>>()) c['cabina_id'] as String],
          personalIds: [for (final c in (p['partida_personal'] as List).cast<Map<String, dynamic>>()) c['personal_id'] as String],
        ),
    ]..sort((a, b) => a.inicio.compareTo(b.inicio));
    return Reserva(
      id: f['id'] as String,
      clienteId: f['cliente_id'] as String,
      partidas: partidas,
      creadaEn: DateTime.parse(f['creada_en'] as String).toLocal(),
      creadaPor: nombres[f['creada_por']] ?? '',
      estado: deSnake(EstadoReserva.values, f['estado'] as String),
      notas: f['notas'] as String,
      motivoCancelacion: f['motivo_cancelacion'] as String,
    );
  }

  bool _mismoContenido(Reserva a, Reserva b) {
    if (a.clienteId != b.clienteId || a.notas != b.notas || a.partidas.length != b.partidas.length) return false;
    final porId = {for (final p in b.partidas) p.id: p};
    for (final p in a.partidas) {
      final q = porId[p.id];
      if (q == null ||
          p.inicio != q.inicio ||
          p.personas != q.personas ||
          p.zonas != q.zonas ||
          p.cabinaIds.toSet().difference(q.cabinaIds.toSet()).isNotEmpty ||
          q.cabinaIds.toSet().difference(p.cabinaIds.toSet()).isNotEmpty ||
          p.personalIds.toSet().difference(q.personalIds.toSet()).isNotEmpty ||
          q.personalIds.toSet().difference(p.personalIds.toSet()).isNotEmpty) {
        return false;
      }
    }
    return true;
  }

  Map<String, dynamic> _payload(Reserva r) => {
    'id': r.id,
    'cliente_id': r.clienteId,
    'notas': r.notas,
    'partidas': [
      for (final p in r.partidas)
        {
          'id': p.id,
          'servicio_id': p.servicioId,
          'inicio': p.inicio.toUtc().toIso8601String(),
          'personas': p.personas,
          'zonas': p.zonas,
          'cabina_ids': p.cabinaIds,
          'personal_ids': p.personalIds,
        },
    ],
  };

  @override
  Future<void> guardar(Reserva reserva) async {
    final antes = _vistas[reserva.id];
    try {
      // 1) Contenido: se manda completo solo si es nueva o si algo distinto del estado cambió.
      if (antes == null || !_mismoContenido(reserva, antes)) {
        await _c.rpc('guardar_reserva', params: {'p': _payload(reserva)});
      }
      // 2) Estado. Una reserva nueva siempre nace "programada"; si llega con otro estado se lleva ahí.
      final estadoBase = antes?.estado ?? EstadoReserva.programada;
      if (reserva.estado != estadoBase) {
        await _c.rpc('cambiar_estado_reserva', params: {
          'p_id': reserva.id,
          'p_estado': aSnake(reserva.estado.name),
          'p_motivo': reserva.motivoCancelacion,
        });
      }
    } on PostgrestException catch (e) {
      _traducir(e);
    }
  }
}

class MovimientosRepositorySupabase implements MovimientosRepository {
  MovimientosRepositorySupabase(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Movimiento>> listar() async {
    final filas = await leerTodo(_c, 'movimientos', 'id, reserva_id, tipo, monto_centavos, forma, fecha, registrado_por, nota, anula_id');
    final nombres = await nombresDePerfiles(_c);
    return [
      for (final f in filas)
        Movimiento(
          id: f['id'] as String,
          reservaId: f['reserva_id'] as String,
          tipo: deSnake(TipoMovimiento.values, f['tipo'] as String),
          montoCentavos: f['monto_centavos'] as int,
          forma: deSnake(FormaPago.values, f['forma'] as String),
          fecha: DateTime.parse(f['fecha'] as String).toLocal(),
          registradoPor: nombres[f['registrado_por']] ?? '',
          nota: f['nota'] as String,
          anulaId: f['anula_id'] as String?,
        ),
    ];
  }

  @override
  Future<void> registrar(Movimiento m, {required int totalCentavos}) async {
    // El total y las reglas las calcula la base con lo que hay guardado: lo que mande la app no cuenta.
    try {
      await _c.rpc('registrar_movimiento', params: {
        'p_id': m.id,
        'p_reserva_id': m.reservaId,
        'p_tipo': aSnake(m.tipo.name),
        'p_monto_centavos': m.montoCentavos,
        'p_forma': aSnake(m.forma.name),
        'p_nota': m.nota,
        'p_anula_id': m.anulaId,
      });
    } on PostgrestException catch (e) {
      if (e.code == 'P0001') throw MovimientoInvalido(e.message);
      if (e.code == '42501') throw const MovimientoInvalido('No tienes permiso para registrar cobros');
      rethrow;
    }
  }
}
