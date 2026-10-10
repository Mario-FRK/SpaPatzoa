import 'package:supabase_flutter/supabase_flutter.dart';

/// "masajeIndividual" -> "masaje_individual": los valores de los tipos de la base van en snake_case.
String aSnake(String s) => s.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

/// Lo inverso: encuentra el valor del enum cuyo nombre en snake_case es [texto].
T deSnake<T extends Enum>(List<T> valores, String texto) =>
    valores.firstWhere((v) => aSnake(v.name) == texto, orElse: () => throw StateError('Valor desconocido "$texto"'));

/// Lee TODAS las filas de una tabla en páginas de 1,000 (el servidor entrega como máximo eso por consulta;
/// sin paginar, a partir de la fila 1,001 la app "perdería" reservas sin avisar).
Future<List<Map<String, dynamic>>> leerTodo(SupabaseClient c, String tabla, String columnas, {String orden = 'id'}) async {
  const pagina = 1000;
  final filas = <Map<String, dynamic>>[];
  for (var desde = 0;; desde += pagina) {
    final lote = await c.from(tabla).select(columnas).order(orden).range(desde, desde + pagina - 1);
    filas.addAll(lote);
    if (lote.length < pagina) break;
  }
  return filas;
}

/// id -> nombre de todos los perfiles: "quién capturó" se guarda como id y la app lo muestra como nombre.
Future<Map<String, String>> nombresDePerfiles(SupabaseClient c) async {
  final filas = await c.from('perfiles').select('id, nombre');
  return {for (final f in filas) f['id'] as String: f['nombre'] as String};
}

/// Error de la base por violación de unicidad (nombre o teléfono repetido).
bool esDuplicado(Object e) => e is PostgrestException && e.code == '23505';

/// Error de permisos (política de seguridad o permiso de tabla).
bool esSinPermiso(Object e) => e is PostgrestException && (e.code == '42501');
