import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/auth_repository.dart';
import '../../features/auth/modelos_auth.dart';
import '../../features/usuarios/usuarios.dart';
import 'utiles.dart';

// Columnas de db/02_catalogo.sql (perfiles). La función de servidor es supabase/functions/admin-usuarios.

Rol _rol(String texto) => deSnake(Rol.values, texto);

class AuthRepositorySupabase implements AuthRepository {
  AuthRepositorySupabase(this._c);
  final SupabaseClient _c;

  /// El perfil activo de [id], o null si no existe o está desactivado.
  Future<Perfil?> _perfilActivo(String id) async {
    final f = await _c.from('perfiles').select('id, nombre, rol, activo').eq('id', id).maybeSingle();
    if (f == null || f['activo'] != true) return null;
    return Perfil(id: f['id'] as String, nombre: f['nombre'] as String, rol: _rol(f['rol'] as String));
  }

  @override
  Future<Perfil> iniciarSesion(String usuario, String contrasena) async {
    final User? u;
    try {
      // El teclado del celular suele poner mayúscula inicial o un espacio al final: el correo no distingue de eso.
      final r = await _c.auth.signInWithPassword(email: usuario.trim().toLowerCase(), password: contrasena);
      u = r.user;
    } on AuthApiException catch (e) {
      if (e.code == 'email_not_confirmed') {
        throw const CredencialesInvalidas('Ese correo aún no está confirmado. Pídele a la administradora que lo confirme.');
      }
      // Mismo mensaje para "no existe" y "contraseña mala".
      throw const CredencialesInvalidas();
    }
    if (u == null) throw const CredencialesInvalidas();
    final perfil = await _perfilActivo(u.id);
    if (perfil == null) {
      // La persona acertó, pero la cuenta no tiene perfil o fue desactivada: no se deja una sesión a medias.
      await _c.auth.signOut();
      throw const CredencialesInvalidas('Tu cuenta está desactivada o no tiene permisos. Habla con la administradora.');
    }
    return perfil;
  }

  @override
  Future<Perfil?> restaurar(String id) async {
    // Supabase guarda su propia sesión en el dispositivo; aquí solo se comprueba que siga siendo la misma persona y esté activa.
    final u = _c.auth.currentUser;
    if (u == null || u.id != id) return null;
    try {
      // Con tope de tiempo: una red que no responde no debe dejar la pantalla en blanco.
      return await _perfilActivo(id).timeout(const Duration(seconds: 8));
    } catch (_) {
      throw const SinConexion();
    }
  }

  @override
  Future<void> cerrarSesion() => _c.auth.signOut();
}

class UsuariosRepositorySupabase implements UsuariosRepository {
  UsuariosRepositorySupabase(this._c);
  final SupabaseClient _c;

  Usuario _aUsuario(Map<String, dynamic> f) => Usuario(
    id: f['id'] as String,
    nombre: f['nombre'] as String,
    correo: f['correo'] as String,
    rol: _rol(f['rol'] as String),
    activo: f['activo'] as bool,
  );

  @override
  Future<List<Usuario>> listar() async {
    final filas = await leerTodo(_c, 'perfiles', 'id, nombre, correo, rol, activo', orden: 'nombre');
    return [for (final f in filas) _aUsuario(f)];
  }

  /// Llama a la función de servidor (la única que tiene la llave para crear cuentas) y traduce su error.
  Future<Map<String, dynamic>> _funcion(Map<String, dynamic> cuerpo) async {
    try {
      final r = await _c.functions.invoke('admin-usuarios', body: cuerpo);
      return (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    } on FunctionException catch (e) {
      final d = e.details;
      final msg = d is Map && d['error'] is String ? d['error'] as String : 'No se pudo completar la operación';
      throw UsuarioInvalido(msg);
    }
  }

  @override
  Future<Usuario> crear({required String nombre, required String correo, required Rol rol, required String contrasena}) async {
    final r = await _funcion({
      'accion': 'crear',
      'nombre': nombre.trim(),
      'correo': correo.trim(),
      'rol': aSnake(rol.name),
      'contrasena': contrasena,
    });
    return Usuario(id: r['id'] as String, nombre: nombre.trim(), correo: correo.trim().toLowerCase(), rol: rol);
  }

  @override
  Future<void> actualizar(Usuario u) async {
    try {
      // Un UPDATE que la política niega no da error: devuelve 0 filas. Se exige que haya cambiado una.
      final filas = await _c
          .from('perfiles')
          .update({'nombre': u.nombre.trim(), 'rol': aSnake(u.rol.name), 'activo': u.activo})
          .eq('id', u.id)
          .select('id');
      if (filas.isEmpty) throw const UsuarioInvalido('No se pudo guardar: no tienes permiso o la cuenta ya no existe');
    } on PostgrestException catch (e) {
      // "Debe quedar al menos un administrador activo" viene de un trigger de la base.
      if (e.code == 'P0001') throw UsuarioInvalido(e.message);
      rethrow;
    }
  }

  @override
  Future<void> restablecerContrasena(String id, String contrasena) async {
    await _funcion({'accion': 'restablecer_contrasena', 'usuario_id': id, 'contrasena': contrasena});
  }
}
