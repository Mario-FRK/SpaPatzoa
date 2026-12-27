import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/core/widgets/app_shell.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/auth/auth_repository.dart';
import 'package:patzoa/features/auth/modelos_auth.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/pagos/movimientos.dart';
import 'package:patzoa/main.dart';

/// Clientes con "internet" que se puede cortar y que cuenta cuántas veces se leyó.
class _Clientes implements ClientesRepository {
  final base = ClientesRepositoryFalso(const []);
  bool caido = false;
  int lecturas = 0;

  @override
  Future<List<Cliente>> listar() async {
    lecturas++;
    if (caido) throw Exception('sin red');
    return base.listar();
  }

  @override
  Future<void> guardar(Cliente c) => base.guardar(c);
}

class _Auth implements AuthRepository {
  bool caido = false;
  bool desactivada = false;
  static const perfil = Perfil(id: 'u1', nombre: 'Ana', rol: Rol.administrador);

  @override
  Future<Perfil> iniciarSesion(String usuario, String contrasena) async => perfil;

  @override
  Future<Perfil?> restaurar(String id) async {
    if (caido) throw const SinConexion();
    return desactivada ? null : perfil;
  }

  @override
  Future<void> cerrarSesion() async {
    if (caido) throw Exception('sin red');
  }
}

Cliente _cliente(String nombre) => Cliente(id: nombre, nombre: nombre, telefono: '7391234567', creadoEn: DateTime(2026));

Future<ProviderContainer> _abrir(WidgetTester t, _Clientes clientes, [_Auth? auth]) async {
  t.view.physicalSize = const Size(1280, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = ProviderContainer(
    // Sin reintentos automáticos de Riverpod: aquí se prueba el botón y el refresco propios.
    retry: (_, _) => null,
    overrides: [
      clientesRepositoryProvider.overrideWithValue(clientes),
      authRepositoryProvider.overrideWithValue(auth ?? _Auth()),
      // Sin la demostración: esos falsos se arman a partir de los clientes y se quedarían con su fallo.
      reservasRepositoryProvider.overrideWithValue(ReservasRepositoryFalso()),
      movimientosRepositoryProvider.overrideWithValue(MovimientosRepositoryFalso()),
    ],
  );
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
  await t.pumpAndSettle();
  await c.read(sesionProvider.notifier).iniciar('x', 'y');
  await t.pumpAndSettle();
  return c;
}

Future<void> _pasaUnMinuto(WidgetTester t) async {
  await t.pump(AppShell.cadaCuanto);
  await t.pumpAndSettle();
}

List<String> _nombres(ProviderContainer c) => [for (final x in c.read(clientesProvider).value ?? const <Cliente>[]) x.nombre];

void main() {
  group('abrir la app sin internet', () {
    test('no cierra la sesión: entra con el perfil recordado', () async {
      final almacen = AlmacenSesionMemoria();
      await almacen.guardar('u1');
      await almacen.guardarPerfil(_Auth.perfil);
      final perfil = await recuperarSesion(_Auth()..caido = true, almacen);
      expect(perfil?.nombre, 'Ana');
      expect(almacen.leer(), 'u1');
    });

    test('sin perfil recordado pide entrar, pero tampoco borra la sesión', () async {
      final almacen = AlmacenSesionMemoria();
      await almacen.guardar('u1');
      expect(await recuperarSesion(_Auth()..caido = true, almacen), isNull);
      expect(almacen.leer(), 'u1');
    });

    test('con internet, una cuenta desactivada sí se limpia', () async {
      final almacen = AlmacenSesionMemoria();
      await almacen.guardar('u1');
      await almacen.guardarPerfil(_Auth.perfil);
      expect(await recuperarSesion(_Auth()..desactivada = true, almacen), isNull);
      expect(almacen.leer(), isNull);
      expect(almacen.leerPerfil(), isNull);
    });
  });

  testWidgets('si la carga falla se dice, no se muestra un tablero en ceros; Reintentar lo recupera', (t) async {
    final clientes = _Clientes()..caido = true;
    await _abrir(t, clientes);
    expect(find.textContaining('No se pudo cargar'), findsOneWidget);
    expect(find.text('Cola de hoy'), findsNothing);

    clientes.caido = false;
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    expect(find.text('Cola de hoy'), findsOneWidget);
  });

  testWidgets('lo que capture otro equipo aparece solo al minuto', (t) async {
    final clientes = _Clientes();
    final c = await _abrir(t, clientes);
    await clientes.base.guardar(_cliente('Nueva'));
    expect(_nombres(c), isEmpty);
    await _pasaUnMinuto(t);
    expect(_nombres(c), ['Nueva']);
  });

  testWidgets('si el refresco falla se conserva lo que había y se avisa', (t) async {
    final clientes = _Clientes();
    await clientes.base.guardar(_cliente('Lucía'));
    final c = await _abrir(t, clientes);

    clientes.caido = true;
    await _pasaUnMinuto(t);
    expect(find.textContaining('Sin conexión'), findsOneWidget);
    expect(find.text('Cola de hoy'), findsOneWidget);
    expect(_nombres(c), ['Lucía']);

    clientes.caido = false;
    await _pasaUnMinuto(t);
    expect(find.textContaining('Sin conexión'), findsNothing);
  });

  testWidgets('con un diálogo abierto no se cambian los datos', (t) async {
    final clientes = _Clientes();
    final c = await _abrir(t, clientes);
    c.read(routerProvider).go('/clientes');
    await t.pumpAndSettle();
    showDialog<void>(context: t.element(find.byType(AppShell)), builder: (_) => const AlertDialog(content: Text('abierto')));
    await t.pumpAndSettle();
    final antes = clientes.lecturas;
    await _pasaUnMinuto(t);
    expect(clientes.lecturas, antes);
  });

  testWidgets('quien entra después lee datos nuevos, no los de la cuenta anterior', (t) async {
    final clientes = _Clientes();
    final c = await _abrir(t, clientes);
    await c.read(sesionProvider.notifier).cerrar();
    await t.pumpAndSettle();
    await clientes.base.guardar(_cliente('Después'));
    await c.read(sesionProvider.notifier).iniciar('x', 'y');
    await t.pumpAndSettle();
    expect(_nombres(c), ['Después']);
  });

  testWidgets('desactivar la cuenta con la app abierta la saca', (t) async {
    final auth = _Auth();
    final c = await _abrir(t, _Clientes(), auth);
    auth.desactivada = true;
    await _pasaUnMinuto(t);
    expect(c.read(sesionProvider), isNull);
  });

  testWidgets('sin internet, Cerrar sesión igual cierra', (t) async {
    final auth = _Auth();
    final c = await _abrir(t, _Clientes(), auth);
    auth.caido = true;
    await c.read(sesionProvider.notifier).cerrar();
    expect(c.read(sesionProvider), isNull);
  });
}
