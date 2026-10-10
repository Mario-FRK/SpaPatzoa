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

/// Contrato de autenticación. La app solo conoce esta interfaz; hoy la cumple un repositorio
/// falso en memoria y cuando exista el proyecto de Supabase se escribe la implementación real
/// sin tocar ninguna pantalla.
abstract class AuthRepository {
  Future<Perfil> iniciarSesion(String usuario, String contrasena);

  /// Devuelve el perfil de una sesión guardada, o null si ya no existe (usuario dado de baja).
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
/// app no obligue a entrar de nuevo. Guarda SOLO el id del usuario, nunca la contraseña.
abstract class AlmacenSesion {
  String? leer();
  Future<void> guardar(String? id);
}

/// En memoria: es el valor por omisión y el que usan las pruebas.
class AlmacenSesionMemoria implements AlmacenSesion {
  String? _id;
  @override
  String? leer() => _id;
  @override
  Future<void> guardar(String? id) async => _id = id;
}

/// En el dispositivo (localStorage en web, archivo en Windows, preferencias en Android).
class AlmacenSesionDispositivo implements AlmacenSesion {
  AlmacenSesionDispositivo(this._prefs);
  final SharedPreferences _prefs;
  static const _clave = 'sesion_id';

  @override
  String? leer() => _prefs.getString(_clave);

  @override
  Future<void> guardar(String? id) async {
    if (id == null) {
      await _prefs.remove(_clave);
    } else {
      await _prefs.setString(_clave, id);
    }
  }
}

final almacenSesionProvider = Provider<AlmacenSesion>(
  (ref) => AlmacenSesionMemoria(),
);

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
    state = perfil;
  }

  Future<void> cerrar() async {
    await ref.read(authRepositoryProvider).cerrarSesion();
    await ref.read(almacenSesionProvider).guardar(null);
    state = null;
  }
}

final sesionProvider = NotifierProvider<SesionNotifier, Perfil?>(
  SesionNotifier.new,
);
