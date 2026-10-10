import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/modelos_auth.dart';

/// Una cuenta de acceso a la app (administradora o recepcionista). NO son las masajistas: ellas
/// no usan el sistema y viven en "Masajistas".
class Usuario {
  const Usuario({required this.id, required this.nombre, required this.correo, required this.rol, this.activo = true});

  final String id;
  final String nombre;
  final String correo;
  final Rol rol;

  /// No se borra: sus reservas y cobros pasados la referencian. Inactivo = ya no puede entrar.
  final bool activo;

  Usuario copyWith({String? nombre, Rol? rol, bool? activo}) =>
      Usuario(id: id, nombre: nombre ?? this.nombre, correo: correo, rol: rol ?? this.rol, activo: activo ?? this.activo);
}

/// Una regla no se cumple (correo repetido, contraseña corta, última administradora...). El mensaje se muestra tal cual.
class UsuarioInvalido implements Exception {
  const UsuarioInvalido(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}

const contrasenaMinima = 8;

String? validarCorreo(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return 'Obligatorio';
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'Correo no válido';
}

String? validarContrasena(String? v) {
  final t = v ?? '';
  if (t.isEmpty) return 'Obligatoria';
  return t.length < contrasenaMinima ? 'Al menos $contrasenaMinima caracteres' : null;
}

abstract class UsuariosRepository {
  Future<List<Usuario>> listar();

  /// Crea la cuenta (con su acceso) y su perfil. Lanza [UsuarioInvalido] si el correo ya existe o los datos no sirven.
  Future<Usuario> crear({required String nombre, required String correo, required Rol rol, required String contrasena});

  /// Cambia nombre, rol y si está activa. Lanza [UsuarioInvalido] si dejaría al negocio sin administradora activa.
  Future<void> actualizar(Usuario usuario);

  Future<void> restablecerContrasena(String id, String contrasena);
}

/// Cuentas de DEMOSTRACIÓN: las mismas dos con las que se entra en modo de prueba (admin y recep).
List<Usuario> usuariosDemo() => const [
  Usuario(id: 'demo-admin-1', nombre: 'Administración', correo: 'admin@patzoa.demo', rol: Rol.administrador),
  Usuario(id: 'demo-recep-1', nombre: 'Recepción', correo: 'recep@patzoa.demo', rol: Rol.recepcionista),
];

/// En memoria. Repite las reglas de la base (última administradora, correo único) para que las pruebas
/// y la pantalla se comporten igual que con Supabase. Las cuentas que crea NO sirven para iniciar sesión
/// en modo de prueba: ese acceso es solo admin/recep.
class UsuariosRepositoryFalso implements UsuariosRepository {
  UsuariosRepositoryFalso([List<Usuario>? iniciales]) : _items = [...(iniciales ?? usuariosDemo())];
  final List<Usuario> _items;
  int _n = 0;

  @override
  Future<List<Usuario>> listar() async => List.unmodifiable(_items);

  @override
  Future<Usuario> crear({required String nombre, required String correo, required Rol rol, required String contrasena}) async {
    if (nombre.trim().isEmpty) throw const UsuarioInvalido('Escribe el nombre');
    final err = validarCorreo(correo);
    if (err != null) throw UsuarioInvalido(err == 'Obligatorio' ? 'Escribe el correo' : err);
    if (validarContrasena(contrasena) != null) {
      throw const UsuarioInvalido('La contraseña debe tener al menos $contrasenaMinima caracteres');
    }
    final c = correo.trim().toLowerCase();
    if (_items.any((u) => u.correo.toLowerCase() == c)) throw const UsuarioInvalido('Ese correo ya tiene cuenta');
    final u = Usuario(id: 'demo-usuario-${++_n}', nombre: nombre.trim(), correo: c, rol: rol);
    _items.add(u);
    return u;
  }

  @override
  Future<void> actualizar(Usuario usuario) async {
    final i = _items.indexWhere((u) => u.id == usuario.id);
    if (i < 0) throw const UsuarioInvalido('La cuenta no existe');
    if (usuario.nombre.trim().isEmpty) throw const UsuarioInvalido('Escribe el nombre');
    final eraAdmin = _items[i].rol == Rol.administrador && _items[i].activo;
    final seguira = usuario.rol == Rol.administrador && usuario.activo;
    if (eraAdmin && !seguira && !_items.any((u) => u.id != usuario.id && u.rol == Rol.administrador && u.activo)) {
      throw const UsuarioInvalido('Debe quedar al menos un administrador activo');
    }
    _items[i] = usuario.copyWith(nombre: usuario.nombre.trim());
  }

  @override
  Future<void> restablecerContrasena(String id, String contrasena) async {
    if (!_items.any((u) => u.id == id)) throw const UsuarioInvalido('La cuenta no existe');
    if (validarContrasena(contrasena) != null) {
      throw const UsuarioInvalido('La contraseña debe tener al menos $contrasenaMinima caracteres');
    }
  }
}

final usuariosRepositoryProvider = Provider<UsuariosRepository>((ref) => UsuariosRepositoryFalso());

class UsuariosNotifier extends AsyncNotifier<List<Usuario>> {
  @override
  Future<List<Usuario>> build() => ref.read(usuariosRepositoryProvider).listar();

  Future<void> crear({required String nombre, required String correo, required Rol rol, required String contrasena}) async {
    final repo = ref.read(usuariosRepositoryProvider);
    await repo.crear(nombre: nombre, correo: correo, rol: rol, contrasena: contrasena);
    state = AsyncData(await repo.listar());
  }

  Future<void> actualizar(Usuario usuario) async {
    final repo = ref.read(usuariosRepositoryProvider);
    await repo.actualizar(usuario);
    state = AsyncData(await repo.listar());
  }

  Future<void> restablecerContrasena(String id, String contrasena) =>
      ref.read(usuariosRepositoryProvider).restablecerContrasena(id, contrasena);
}

final usuariosProvider = AsyncNotifierProvider<UsuariosNotifier, List<Usuario>>(UsuariosNotifier.new);
