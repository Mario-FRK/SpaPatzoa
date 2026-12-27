import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'modelos_auth.dart';

/// Credenciales incorrectas. Un mismo mensaje para "no existe" y "contraseña mala":
/// distinguirlos le diría a un extraño qué usuarios están registrados.
class CredencialesInvalidas implements Exception {
  const CredencialesInvalidas([this.mensaje = 'Usuario o contraseña incorrectos']);

  /// Casi siempre el genérico; cambia solo cuando la persona SÍ acertó pero su cuenta está desactivada
  /// (ahí ya no hay nada que ocultar y decirlo evita llamadas a la administradora sin saber por qué).
  final String mensaje;
  @override
  String toString() => mensaje;
}

/// No se pudo preguntar al servidor (sin internet o caído). No significa que la cuenta ya no sirva.
class SinConexion implements Exception {
  const SinConexion();
}

/// Contrato de autenticación. La app solo conoce esta interfaz; hoy la cumple un repositorio
/// falso en memoria y cuando exista el proyecto de Supabase se escribe la implementación real
/// sin tocar ninguna pantalla.
abstract class AuthRepository {
  Future<Perfil> iniciarSesion(String usuario, String contrasena);

  /// Devuelve el perfil de una sesión guardada, o null si ya no existe (usuario dado de baja).
  /// Lanza [SinConexion] si no hay forma de comprobarlo.
  Future<Perfil?> restaurar(String id);
  Future<void> cerrarSesion();
}

/// Implementación de DESARROLLO: dos usuarios de demostración en memoria, con contraseña
/// trivial a propósito para poder probar rápido. Se reemplaza por la de Supabase; no debe
/// llegar a producción.
class AuthRepositoryFalso implements AuthRepository {
  static const _usuarios = {
    'admin': Perfil(
      id: 'demo-admin-1',
      nombre: 'Administración',
      rol: Rol.administrador,
    ),
    'recep': Perfil(
      id: 'demo-recep-1',
      nombre: 'Recepción',
      rol: Rol.recepcionista,
    ),
  };
  static const _contrasena = '123';

  @override
  Future<Perfil> iniciarSesion(String usuario, String contrasena) async {
    final perfil = _usuarios[usuario.trim().toLowerCase()];
    if (perfil == null || contrasena != _contrasena) {
      throw const CredencialesInvalidas();
    }
    return perfil;
  }

  @override
  Future<Perfil?> restaurar(String id) async {
    for (final p in _usuarios.values) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  Future<void> cerrarSesion() async {}
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepositoryFalso(),
);

/// Dónde se recuerda quién tenía la sesión abierta, para que recargar la página o reabrir la
/// app no obligue a entrar de nuevo. Guarda id, nombre y rol, nunca la contraseña.
abstract class AlmacenSesion {
  String? leer();

  /// Guardar null borra también el perfil recordado.
  Future<void> guardar(String? id);

  /// Copia del perfil para poder abrir sin internet. Los permisos de verdad los pone la base.
  Perfil? leerPerfil();
  Future<void> guardarPerfil(Perfil perfil);
}

/// En memoria: es el valor por omisión y el que usan las pruebas.
class AlmacenSesionMemoria implements AlmacenSesion {
  String? _id;
  Perfil? _perfil;
  @override
  String? leer() => _id;
  @override
  Future<void> guardar(String? id) async {
    _id = id;
    if (id == null) _perfil = null;
  }

  @override
  Perfil? leerPerfil() => _perfil;
  @override
  Future<void> guardarPerfil(Perfil perfil) async => _perfil = perfil;
}

/// En el dispositivo (localStorage en web, archivo en Windows, preferencias en Android).
class AlmacenSesionDispositivo implements AlmacenSesion {
  AlmacenSesionDispositivo(this._prefs);
  final SharedPreferences _prefs;
  static const _clave = 'sesion_id';
  static const _clavePerfil = 'sesion_perfil';

  @override
  Perfil? leerPerfil() {
    final texto = _prefs.getString(_clavePerfil);
    if (texto == null) return null;
    try {
      final m = jsonDecode(texto) as Map<String, dynamic>;
      return Perfil(id: m['id'] as String, nombre: m['nombre'] as String, rol: Rol.values.byName(m['rol'] as String));
    } catch (_) {
      return null; // Dato dañado o de una versión anterior: se vuelve a pedir el ingreso.
    }
  }

  @override
  Future<void> guardarPerfil(Perfil p) async {
    await _prefs.setString(_clavePerfil, jsonEncode({'id': p.id, 'nombre': p.nombre, 'rol': p.rol.name}));
  }

  @override
  String? leer() => _prefs.getString(_clave);

  @override
  Future<void> guardar(String? id) async {
    if (id == null) {
      await _prefs.remove(_clave);
      await _prefs.remove(_clavePerfil);
    } else {
      await _prefs.setString(_clave, id);
    }
  }
}

final almacenSesionProvider = Provider<AlmacenSesion>(
  (ref) => AlmacenSesionMemoria(),
);

/// Quién sigue dentro al abrir la app. Sin internet NO se cierra la sesión: se usa el perfil recordado.
Future<Perfil?> recuperarSesion(AuthRepository repo, AlmacenSesion almacen) async {
  final id = almacen.leer();
  if (id == null) return null;
  try {
    final perfil = await repo.restaurar(id);
    if (perfil == null) {
      // Alguien que ya no existe o fue desactivado: se limpia, no se deja colgado.
      await almacen.guardar(null);
    } else {
      await almacen.guardarPerfil(perfil);
    }
    return perfil;
  } on SinConexion {
    final recordado = almacen.leerPerfil();
    return recordado?.id == id ? recordado : null;
  }
}

/// Perfil recuperado al arrancar (lo resuelve `main` antes de dibujar nada, para que el
/// router no muestre un instante la pantalla de ingreso a quien ya tenía sesión).
final sesionInicialProvider = Provider<Perfil?>((ref) => null);

/// Sesión actual: `null` si no hay nadie dentro. El router escucha esto para decidir
/// entre la pantalla de ingreso y la app.
class SesionNotifier extends Notifier<Perfil?> {
  @override
  Perfil? build() => ref.read(sesionInicialProvider);

  Future<void> iniciar(String usuario, String contrasena) async {
    final perfil = await ref
        .read(authRepositoryProvider)
        .iniciarSesion(usuario, contrasena);
    await ref.read(almacenSesionProvider).guardar(perfil.id);
    await ref.read(almacenSesionProvider).guardarPerfil(perfil);
    state = perfil;
  }

  /// Vuelve a comprobar la cuenta con la app abierta: desactivarla la saca, cambiar el rol se nota.
  Future<void> revalidar() async {
    final actual = state;
    if (actual == null) return;
    final perfil = await ref.read(authRepositoryProvider).restaurar(actual.id);
    if (state?.id != actual.id) return;
    if (perfil == null) return cerrar();
    if (perfil.nombre != actual.nombre || perfil.rol != actual.rol) {
      await ref.read(almacenSesionProvider).guardarPerfil(perfil);
      state = perfil;
    }
  }

  Future<void> cerrar() async {
    try {
      await ref.read(authRepositoryProvider).cerrarSesion();
    } catch (_) {
      // Sin red el servidor no se entera, pero en este equipo la sesión se cierra igual.
    }
    await ref.read(almacenSesionProvider).guardar(null);
    state = null;
  }
}

final sesionProvider = NotifierProvider<SesionNotifier, Perfil?>(
  SesionNotifier.new,
);
