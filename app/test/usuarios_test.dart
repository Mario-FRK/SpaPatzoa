import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/auth/modelos_auth.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/usuarios/usuarios.dart';
import 'package:patzoa/main.dart';

final _base = DateTime(2026, 10, 12, 9);

Future<ProviderContainer> _abrir(WidgetTester t, {String usuario = 'admin', Size tam = const Size(1300, 1000)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = ProviderContainer(overrides: [
    ahoraProvider.overrideWithValue(_base),
    clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(_base))),
  ]);
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
  await t.pumpAndSettle();
  await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), usuario);
  await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
  await t.tap(find.text('Entrar'));
  await t.pumpAndSettle();
  c.read(routerProvider).go('/usuarios');
  await t.pumpAndSettle();
  return c;
}

void main() {
  group('reglas (repositorio)', () {
    test('correo repetido, contraseña corta y última administradora', () async {
      final r = UsuariosRepositoryFalso();
      await expectLater(
        r.crear(nombre: 'X', correo: 'ADMIN@patzoa.demo', rol: Rol.recepcionista, contrasena: '12345678'),
        throwsA(isA<UsuarioInvalido>().having((e) => e.mensaje, 'mensaje', 'Ese correo ya tiene cuenta')),
      );
      await expectLater(
        r.crear(nombre: 'X', correo: 'x@patzoa.mx', rol: Rol.recepcionista, contrasena: '1234567'),
        throwsA(isA<UsuarioInvalido>()),
      );
      final admin = (await r.listar()).firstWhere((u) => u.rol == Rol.administrador);
      await expectLater(r.actualizar(admin.copyWith(activo: false)), throwsA(isA<UsuarioInvalido>()));
      await expectLater(r.actualizar(admin.copyWith(rol: Rol.recepcionista)), throwsA(isA<UsuarioInvalido>()));
      // Con una segunda administradora ya sí se puede.
      await r.crear(nombre: 'Otra', correo: 'otra@patzoa.mx', rol: Rol.administrador, contrasena: '12345678');
      await r.actualizar(admin.copyWith(activo: false));
    });
  });

  testWidgets('la administradora ve la lista y crea una cuenta', (t) async {
    await _abrir(t);
    expect(find.text('Administración (tú)'), findsOneWidget);
    expect(find.text('recep@patzoa.demo'), findsOneWidget);

    await t.tap(find.text('Nuevo usuario'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Mariana López');
    await t.enterText(find.widgetWithText(TextFormField, 'Correo'), 'mariana@patzoa.mx');
    await t.enterText(find.widgetWithText(TextFormField, 'Contraseña inicial'), 'corta');
    await t.tap(find.text('Crear cuenta'));
    await t.pumpAndSettle();
    expect(find.text('Al menos 8 caracteres'), findsOneWidget); // no se cierra: corrige
    await t.enterText(find.widgetWithText(TextFormField, 'Contraseña inicial'), 'segura-123');
    await t.tap(find.text('Crear cuenta'));
    await t.pumpAndSettle();
    expect(find.text('Mariana López'), findsOneWidget);
    expect(find.text('Cuenta de Mariana López creada'), findsOneWidget);
  });

  testWidgets('correo repetido: avisa y no cierra en falso', (t) async {
    await _abrir(t);
    await t.tap(find.text('Nuevo usuario'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Otra Recepción');
    await t.enterText(find.widgetWithText(TextFormField, 'Correo'), 'recep@patzoa.demo');
    await t.enterText(find.widgetWithText(TextFormField, 'Contraseña inicial'), 'segura-123');
    await t.tap(find.text('Crear cuenta'));
    await t.pumpAndSettle();
    expect(find.text('Ese correo ya tiene cuenta'), findsOneWidget);
    // El diálogo sigue abierto y lo escrito se conserva.
    expect(find.text('Otra Recepción'), findsOneWidget);
    expect(find.text('Crear cuenta'), findsOneWidget);
  });

  testWidgets('desactivar a otra persona; la propia cuenta no se puede bloquear', (t) async {
    final c = await _abrir(t);
    await t.tap(find.byKey(const ValueKey('editar-demo-recep-1')));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Desactivada'), findsOneWidget);
    expect((await c.read(usuariosProvider.future)).firstWhere((u) => u.id == 'demo-recep-1').activo, isFalse);

    // Su propia cuenta: el interruptor está bloqueado y se explica por qué.
    await t.tap(find.byKey(const ValueKey('editar-demo-admin-1')));
    await t.pumpAndSettle();
    expect(find.textContaining('No puedes desactivar ni cambiar el rol de tu propia cuenta'), findsOneWidget);
    expect(t.widget<Switch>(find.byType(Switch)).onChanged, isNull);
  });

  testWidgets('nueva contraseña: valida y confirma', (t) async {
    await _abrir(t);
    await t.tap(find.byKey(const ValueKey('clave-demo-recep-1')));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Contraseña nueva'), '123');
    await t.tap(find.text('Cambiar'));
    await t.pumpAndSettle();
    expect(find.text('Al menos 8 caracteres'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Contraseña nueva'), 'nueva-clave-1');
    await t.tap(find.text('Cambiar'));
    await t.pumpAndSettle();
    expect(find.text('Contraseña de Recepción cambiada'), findsOneWidget);
  });

  testWidgets('recepción no ve Usuarios y la ruta a mano la regresa al inicio', (t) async {
    final c = await _abrir(t, usuario: 'recep');
    expect(c.read(routerProvider).state.matchedLocation, '/');
    expect(find.text('Usuarios'), findsNothing);
  });

  testWidgets('en el iPhone cabe y se llega desde "Más"', (t) async {
    final c = await _abrir(t, tam: const Size(393, 852));
    c.read(routerProvider).go('/');
    await t.pumpAndSettle();
    await t.tap(find.text('Más'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('mas-/usuarios')));
    await t.pumpAndSettle();
    expect(find.text('recep@patzoa.demo'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
