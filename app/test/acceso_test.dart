import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/auth/auth_repository.dart';
import 'package:patzoa/main.dart';

Future<ProviderContainer> _abrir(WidgetTester t) async {
  // Pantalla ancha: menú lateral, como en tablet o escritorio.
  t.view.physicalSize = const Size(1400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: container, child: const PatzoaApp()));
  await t.pumpAndSettle();
  return container;
}

Future<void> _entrar(WidgetTester t, String correo, String contrasena) async {
  await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), correo);
  await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), contrasena);
  await t.tap(find.text('Entrar'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('sin sesión solo se ve el ingreso', (t) async {
    await _abrir(t);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Agenda'), findsNothing);
  });

  testWidgets('contraseña incorrecta muestra el error y no entra', (t) async {
    await _abrir(t);
    await _entrar(t, 'admin', 'mala');
    expect(find.text('Usuario o contraseña incorrectos'), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('el administrador ve Reportes y entra a su ruta', (t) async {
    final c = await _abrir(t);
    await _entrar(t, 'admin', '123');
    expect(find.text('Reportes'), findsOneWidget);
    c.read(routerProvider).go('/reportes');
    await t.pumpAndSettle();
    expect(find.text('Este módulo se construye en un paso próximo.'), findsOneWidget);
  });

  testWidgets('recepción no ve Reportes y la ruta escrita a mano la regresa al inicio', (t) async {
    final c = await _abrir(t);
    await _entrar(t, 'recep', '123');
    expect(find.text('Agenda'), findsOneWidget);
    expect(find.text('Reportes'), findsNothing);
    c.read(routerProvider).go('/reportes');
    await t.pumpAndSettle();
    expect(find.text('Hola, Recepción'), findsOneWidget);
  });

  testWidgets('cerrar sesión regresa al ingreso', (t) async {
    await _abrir(t);
    await _entrar(t, 'recep', '123');
    await t.tap(find.byTooltip('Cerrar sesión'));
    await t.pumpAndSettle();
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  group('recargar la página', () {
    // Simula "recargar": un contenedor nuevo (app nueva) que comparte el mismo almacén de sesión.
    Future<void> arrancar(WidgetTester t, AlmacenSesion almacen) async {
      t.view.physicalSize = const Size(1400, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = AuthRepositoryFalso();
      final id = almacen.leer();
      final perfil = id == null ? null : await repo.restaurar(id);
      final c = ProviderContainer(overrides: [
        almacenSesionProvider.overrideWithValue(almacen),
        sesionInicialProvider.overrideWithValue(perfil),
      ]);
      addTearDown(c.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
      await t.pumpAndSettle();
    }

    testWidgets('quien tenía sesión sigue dentro, con su mismo rol', (t) async {
      final almacen = AlmacenSesionMemoria();
      await arrancar(t, almacen);
      await _entrar(t, 'recep', '123');
      expect(find.text('Hola, Recepción'), findsOneWidget);
      expect(almacen.leer(), isNotNull);

      await arrancar(t, almacen); // "recarga"
      expect(find.text('Iniciar sesión'), findsNothing);
      expect(find.text('Hola, Recepción'), findsOneWidget);
      expect(find.text('Reportes'), findsNothing);
    });

    testWidgets('al cerrar sesión ya no se recupera', (t) async {
      final almacen = AlmacenSesionMemoria();
      await arrancar(t, almacen);
      await _entrar(t, 'admin', '123');
      await t.tap(find.byTooltip('Cerrar sesión'));
      await t.pumpAndSettle();
      expect(almacen.leer(), isNull);

      await arrancar(t, almacen);
      expect(find.text('Iniciar sesión'), findsOneWidget);
    });

    test('una sesión guardada de alguien que ya no existe no se restaura', () async {
      expect(await AuthRepositoryFalso().restaurar('usuario-borrado'), isNull);
    });

    test('la contraseña nunca se guarda: solo el id', () async {
      final almacen = AlmacenSesionMemoria();
      final c = ProviderContainer(overrides: [almacenSesionProvider.overrideWithValue(almacen)]);
      addTearDown(c.dispose);
      await c.read(sesionProvider.notifier).iniciar('admin', '123');
      expect(almacen.leer(), 'demo-admin-1');
    });
  });
}
