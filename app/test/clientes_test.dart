import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/main.dart';

// Fecha fija: así el filtro de "cumpleaños del mes" no depende del día en que se corran las pruebas.
final _hoy = DateTime(2026, 10, 9);

void main() {
  group('teléfono', () {
    test('valida entre 10 y 15 dígitos, con o sin separadores', () {
      expect(validarTelefono('777 341 3529'), isNull);
      expect(validarTelefono('(777) 341-3529'), isNull);
      expect(validarTelefono('+52 777 341 3529'), isNull);
      expect(validarTelefono(''), 'Obligatorio');
      expect(validarTelefono('341 3529'), isNotNull);
      expect(validarTelefono('1234567890123456'), isNotNull);
    });

    test('se guarda solo con dígitos y se muestra con espacios', () {
      expect(soloDigitos('(777) 341-3529'), '7773413529');
      expect(formatearTelefono('7773413529'), '777 341 3529');
      // Un número extranjero no se parte en grupos que no le corresponden.
      expect(formatearTelefono('14155552671'), '14155552671');
    });
  });

  group('cumpleaños sin año', () {
    test('acepta fechas reales y rechaza las imposibles', () {
      expect(leerDiaMes('18/10'), (18, 10));
      expect(leerDiaMes('29/02'), (29, 2)); // existe en años bisiestos
      expect(leerDiaMes('31/04'), isNull);
      expect(leerDiaMes('00/01'), isNull);
      expect(leerDiaMes('15/13'), isNull);
      expect(leerDiaMes('1/1'), isNull);
      expect(formatearDiaMes(5, 3), '05/03');
    });
  });

  group('búsqueda', () {
    final c = Cliente(id: '1', nombre: 'Lucía Hernández', telefono: '7773413529', creadoEn: _hoy);
    test('ignora acentos y mayúsculas', () {
      expect(coincideBusqueda(c, 'lucia'), isTrue);
      expect(coincideBusqueda(c, 'HERNANDEZ'), isTrue);
      expect(coincideBusqueda(c, 'pedro'), isFalse);
    });

    test('encuentra por parte del teléfono, pero no con menos de 3 dígitos', () {
      expect(coincideBusqueda(c, '341 35'), isTrue);
      expect(coincideBusqueda(c, '77'), isFalse);
      expect(coincideBusqueda(c, ''), isTrue);
    });
  });

  group('repositorio', () {
    test('rechaza un teléfono ya registrado a nombre de otro, pero deja guardarse a sí mismo', () async {
      final repo = ClientesRepositoryFalso(clientesDemo(_hoy));
      final lucia = (await repo.listar()).first;
      await expectLater(
        repo.guardar(Cliente(id: 'nuevo', nombre: 'Otra persona', telefono: lucia.telefono, creadoEn: _hoy)),
        throwsA(isA<ClienteDuplicado>().having((e) => e.toString(), 'mensaje', contains(lucia.nombre))),
      );
      await repo.guardar(lucia.copyWith(notas: 'Nueva nota'));
      expect((await repo.listar()).first.notas, 'Nueva nota');
    });

    test('los clientes de demo son inventados y sin teléfonos repetidos', () {
      final d = clientesDemo(_hoy);
      expect(d.map((c) => c.telefono).toSet().length, d.length);
      expect(d.every((c) => c.telefono.endsWith('1') || c.telefono.startsWith('777000')), isTrue);
    });
  });

  group('pantalla', () {
    Future<ProviderContainer> abrir(WidgetTester t, String usuario) async {
      t.view.physicalSize = const Size(1400, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final c = ProviderContainer(overrides: [
        ahoraProvider.overrideWithValue(_hoy),
        clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(_hoy))),
      ]);
      addTearDown(c.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), usuario);
      await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
      await t.tap(find.text('Entrar'));
      await t.pumpAndSettle();
      c.read(routerProvider).go('/clientes');
      await t.pumpAndSettle();
      return c;
    }

    testWidgets('recepción ve la cartera, la busca y filtra por cumpleaños del mes', (t) async {
      await abrir(t, 'recep');
      expect(find.text('Lucía Hernández'), findsOneWidget);
      expect(find.text('Ricardo Solís'), findsOneWidget);
      expect(find.text('6 clientes en la cartera.'), findsOneWidget);

      await t.enterText(find.widgetWithText(TextFormField, 'Buscar por nombre o teléfono'), 'lucia');
      await t.pumpAndSettle();
      expect(find.text('Lucía Hernández'), findsOneWidget);
      expect(find.text('Ricardo Solís'), findsNothing);

      await t.enterText(find.widgetWithText(TextFormField, 'Buscar por nombre o teléfono'), '000 0004');
      await t.pumpAndSettle();
      expect(find.text('Jorge Medina'), findsOneWidget);

      await t.enterText(find.widgetWithText(TextFormField, 'Buscar por nombre o teléfono'), '');
      await t.tap(find.textContaining('Cumpleaños de octubre'));
      await t.pumpAndSettle();
      // Lucía y Jorge cumplen en octubre; el resto no.
      expect(find.text('Lucía Hernández'), findsOneWidget);
      expect(find.text('Jorge Medina'), findsOneWidget);
      expect(find.text('Sofía Ramírez'), findsNothing);
    });

    testWidgets('recepción registra un cliente nuevo y no se permite repetir el teléfono', (t) async {
      final c = await abrir(t, 'recep');
      await t.tap(find.text('Nuevo cliente'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Valeria Núñez');
      await t.enterText(find.widgetWithText(TextFormField, 'Teléfono'), '777 123 4567');
      await t.enterText(find.widgetWithText(TextFormField, 'Cumpleaños (día/mes)'), '0903');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();

      final nueva = c.read(clientesProvider).requireValue.last;
      expect(nueva.nombre, 'Valeria Núñez');
      expect(nueva.telefono, '7771234567'); // guardado sin espacios
      expect((nueva.cumpleDia, nueva.cumpleMes), (9, 3)); // la barra se puso sola
      expect(nueva.aceptaMensajes, isFalse); // el consentimiento no se da por hecho
      expect(find.text('Valeria Núñez'), findsOneWidget);

      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await t.tap(find.text('Nuevo cliente'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Alguien más');
      await t.enterText(find.widgetWithText(TextFormField, 'Teléfono'), '7770000002');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Ese teléfono ya está registrado a nombre de Marco Aguilar'), findsOneWidget);
    });

    testWidgets('los datos no válidos no dejan guardar', (t) async {
      await abrir(t, 'admin');
      await t.tap(find.text('Nuevo cliente'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Prueba');
      await t.enterText(find.widgetWithText(TextFormField, 'Teléfono'), '123');
      await t.enterText(find.widgetWithText(TextFormField, 'Correo (opcional)'), 'no-es-correo');
      await t.enterText(find.widgetWithText(TextFormField, 'Cumpleaños (día/mes)'), '3104');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Debe tener al menos 10 dígitos'), findsOneWidget);
      expect(find.text('Correo no válido'), findsOneWidget);
      expect(find.text('Usa día/mes, por ejemplo 18/10'), findsOneWidget);
      expect(find.text('Nuevo cliente'), findsWidgets); // el diálogo sigue abierto
    });

    testWidgets('archivar un cliente lo quita de la lista pero se recupera con "Ver archivados"', (t) async {
      final c = await abrir(t, 'admin');
      await t.tap(find.text('Ricardo Solís'));
      await t.pumpAndSettle();
      expect(find.text('Editar cliente'), findsOneWidget);
      await t.tap(find.widgetWithText(SwitchListTile, 'Activo'));
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(c.read(clientesProvider).requireValue.firstWhere((x) => x.nombre == 'Ricardo Solís').activo, isFalse);
      expect(find.text('Ricardo Solís'), findsNothing);
      expect(find.text('5 clientes en la cartera.'), findsOneWidget);

      await t.tap(find.text('Ver archivados'));
      await t.pumpAndSettle();
      expect(find.text('Ricardo Solís'), findsOneWidget);
      expect(find.text('Archivado'), findsOneWidget);
    });
  });
}
