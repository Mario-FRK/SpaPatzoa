import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/cabinas/cabinas.dart';
import '../../features/clientes/clientes.dart';
import '../../features/masajistas/personal.dart';
import '../../features/servicios/modelos_servicio.dart';
import '../../features/servicios/servicios_repository.dart';
import 'utiles.dart';

// Los nombres de columnas salen de db/02_catalogo.sql y db/03_clientes.sql.

class ServiciosRepositorySupabase implements ServiciosRepository {
  ServiciosRepositorySupabase(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Servicio>> listar() async {
    final filas = await leerTodo(_c, 'servicios', '*', orden: 'nombre');
    return [
      for (final f in filas)
        Servicio(
          id: f['id'] as String,
          nombre: f['nombre'] as String,
          categoria: deSnake(CategoriaServicio.values, f['categoria'] as String),
          duracionMin: f['duracion_min'] as int,
          tipoPrecio: deSnake(TipoPrecio.values, f['tipo_precio'] as String),
          precioCentavos: f['precio_centavos'] as int?,
          precioZonaCentavos: f['precio_zona_centavos'] as int?,
          limpiezaMin: f['limpieza_min'] as int,
          personasMax: f['personas_max'] as int,
          terapeutas: f['terapeutas'] as int,
          terapeutasMin: f['terapeutas_min'] as int,
          lugar: deSnake(Lugar.values, f['lugar'] as String),
          grupal: f['grupal'] as bool,
          duracionPorConfirmar: f['duracion_por_confirmar'] as bool,
          notas: f['notas'] as String,
          activo: f['activo'] as bool,
        ),
    ];
  }

  @override
  Future<void> guardar(Servicio s) async {
    try {
      await _c.from('servicios').upsert({
        'id': s.id,
        'nombre': s.nombre,
        'categoria': aSnake(s.categoria.name),
        'duracion_min': s.duracionMin,
        'tipo_precio': aSnake(s.tipoPrecio.name),
        'precio_centavos': s.precioCentavos,
        'precio_zona_centavos': s.precioZonaCentavos,
        'limpieza_min': s.limpiezaMin,
        'personas_max': s.personasMax,
        'terapeutas': s.terapeutas,
        'terapeutas_min': s.terapeutasMin,
        'lugar': aSnake(s.lugar.name),
        'grupal': s.grupal,
        'duracion_por_confirmar': s.duracionPorConfirmar,
        'notas': s.notas,
        'activo': s.activo,
      });
    } catch (e) {
      if (esDuplicado(e)) throw ServicioDuplicado(s.nombre);
      rethrow;
    }
  }
}

class CabinasRepositorySupabase implements CabinasRepository {
  CabinasRepositorySupabase(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Cabina>> listar() async {
    final filas = await leerTodo(_c, 'cabinas', '*', orden: 'nombre');
    return [
      for (final f in filas)
        Cabina(id: f['id'] as String, nombre: f['nombre'] as String, notas: f['notas'] as String, activa: f['activa'] as bool),
    ];
  }

  @override
  Future<void> guardar(Cabina c) async {
    try {
      await _c.from('cabinas').upsert({'id': c.id, 'nombre': c.nombre, 'notas': c.notas, 'activa': c.activa});
    } catch (e) {
      if (esDuplicado(e)) throw CabinaDuplicada(c.nombre);
      rethrow;
    }
  }
}

class PersonalRepositorySupabase implements PersonalRepository {
  PersonalRepositorySupabase(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Personal>> listar() async {
    final filas = await leerTodo(_c, 'personal', '*', orden: 'nombre');
    return [
      for (final f in filas)
        Personal(
          id: f['id'] as String,
          nombre: f['nombre'] as String,
          tipo: deSnake(TipoPersonal.values, f['tipo'] as String),
          notas: f['notas'] as String,
          activo: f['activo'] as bool,
        ),
    ];
  }

  @override
  Future<void> guardar(Personal p) async {
    try {
      await _c.from('personal').upsert({
        'id': p.id,
        'nombre': p.nombre,
        'tipo': aSnake(p.tipo.name),
        'notas': p.notas,
        'activo': p.activo,
      });
    } catch (e) {
      if (esDuplicado(e)) throw PersonalDuplicado(p.nombre);
      rethrow;
    }
  }
}

class ClientesRepositorySupabase implements ClientesRepository {
  ClientesRepositorySupabase(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Cliente>> listar() async {
    final filas = await leerTodo(_c, 'clientes', 'id, nombre, telefono, correo, cumple_dia, cumple_mes, origen, notas, acepta_mensajes, activo, creado_en');
    return [
      for (final f in filas)
        Cliente(
          id: f['id'] as String,
          nombre: f['nombre'] as String,
          telefono: f['telefono'] as String,
          creadoEn: DateTime.parse(f['creado_en'] as String).toLocal(),
          correo: f['correo'] as String,
          cumpleDia: f['cumple_dia'] as int?,
          cumpleMes: f['cumple_mes'] as int?,
          origen: f['origen'] == null ? null : deSnake(OrigenCliente.values, f['origen'] as String),
          notas: f['notas'] as String,
          aceptaMensajes: f['acepta_mensajes'] as bool,
          activo: f['activo'] as bool,
        ),
    ];
  }

  @override
  Future<void> guardar(Cliente c) async {
    try {
      await _c.from('clientes').upsert({
        'id': c.id,
        'nombre': c.nombre,
        'telefono': c.telefono,
        'correo': c.correo,
        'cumple_dia': c.cumpleDia,
        'cumple_mes': c.cumpleMes,
        'origen': c.origen == null ? null : aSnake(c.origen!.name),
        'notas': c.notas,
        'acepta_mensajes': c.aceptaMensajes,
        'activo': c.activo,
      });
    } catch (e) {
      if (esDuplicado(e)) {
        // Solo el teléfono es único en clientes: se busca a quién pertenece para decírselo a quien captura.
        final otro = await _c.from('clientes').select('nombre').eq('telefono', c.telefono).neq('id', c.id).maybeSingle();
        throw ClienteDuplicado(otro?['nombre'] as String? ?? 'otro cliente');
      }
      rethrow;
    }
  }
}
