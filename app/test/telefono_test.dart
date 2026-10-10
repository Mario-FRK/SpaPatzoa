import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/main.dart';

// iPhone 16 (393x852), el más angosto que se atiende; el 16 Pro Max mide 440x956.
// Un desbordamiento (franja amarilla y negra) es una excepción en pruebas: si pasa, la prueba falla.
final _base = DateTime(2026, 10, 12, 9);

Future<ProviderContainer> _abrir(WidgetTester t, Size tamano) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = ProviderContainer(overrides: [
    ahoraProvider.overrideWithValue(_base),
    clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(_base))),
  ]);
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
  await t.pumpAndSettle();
  await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), 'admin');
  await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
  await t.tap(find.text('Entrar'));
  await t.pumpAndSettle();
  return c;
}

void main() {
  // Teléfonos (iPhone 16 y 16 Pro Max) y tabletas (vertical y horizontal, chica y grande).
  for (final tam in const [Size(393, 852), Size(440, 956), Size(600, 960), Size(768, 1024), Size(1024, 768), Size(1280, 800)]) {
    for (final ruta in const ['/', '/agenda', '/clientes', '/servicios', '/cabinas', '/masajistas', '/reportes']) {
      testWidgets('pantalla ${tam.width.toInt()}x${tam.height.toInt()}: $ruta sin desbordes', (t) async {
        final c = await _abrir(t, tam);
        c.read(routerProvider).go(ruta);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('menú del teléfono: 4 accesos y "Más" lleva al resto (incluido Reportes de la administradora)', (t) async {
    final c = await _abrir(t, const Size(393, 852));
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await t.tap(find.text('Más'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('mas-/reportes')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('mas-/reportes')));
    await t.pumpAndSettle();
    expect(c.read(routerProvider).state.matchedLocation, '/reportes');
    expect(find.text('Servicios atendidos'), findsOneWidget);
  });

  testWidgets('formulario de nueva reserva cabe en el iPhone 16', (t) async {
    await _abrir(t, const Size(393, 852)).then((c) => c.read(routerProvider).go('/agenda'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nueva reserva'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Elegir servicio'), findsOneWidget);
  });

  testWidgets('Inicio en tablet horizontal (1024x768): cola y cabinas lado a lado', (t) async {
    final c = await _abrir(t, const Size(1024, 768));
    c.read(routerProvider).go('/');
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('Cabinas ahora')).dy, t.getTopLeft(find.text('Cola de hoy')).dy);
    expect(t.getTopLeft(find.text('Cabinas ahora')).dx, greaterThan(t.getTopLeft(find.text('Cola de hoy')).dx));
  });

  testWidgets('Inicio en tablet vertical (768x1024): una columna, el panel va debajo', (t) async {
    final c = await _abrir(t, const Size(768, 1024));
    c.read(routerProvider).go('/');
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('Cabinas ahora')).dy, greaterThan(t.getTopLeft(find.text('Cola de hoy')).dy));
  });
}
