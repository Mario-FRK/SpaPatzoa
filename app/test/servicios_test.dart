import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/formato.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/servicios/modelos_servicio.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';
import 'package:patzoa/features/servicios/servicios_repository.dart';
import 'package:patzoa/main.dart';

void main() {
  group('dinero', () {
    test('formatea centavos como pesos', () {
      expect(formatearPesos(35000), '\$350');
      expect(formatearPesos(110000), '\$1,100');
      expect(formatearPesos(35050), '\$350.50');
      expect(formatearPesos(0), '\$0');
    });

    test('lee lo que escribe una persona', () {
      expect(leerPesos('1100'), 110000);
      expect(leerPesos('\$1,100.5'), 110050);
      expect(leerPesos('350.50'), 35050);
      expect(leerPesos(''), isNull);
      expect(leerPesos('abc'), isNull);
      expect(leerPesos('-5'), isNull);
      expect(leerPesos('1e3'), isNull);
      expect(leerPesos('1.234'), isNull);
    });

    test('la búsqueda ignora acentos y mayúsculas', () {
      expect(sinAcentos('Reflexología'), 'reflexologia');
      expect(sinAcentos('NIÑOS'), 'ninos');
    });
  });

  group('catálogo inicial (del PDF)', () {
    final todos = serviciosIniciales();

    test('trae los 40 servicios sin nombres repetidos', () {
      expect(todos.length, 40);
      expect(todos.map((s) => sinAcentos(s.nombre)).toSet().length, todos.length);
    });

    test('todos tienen duración razonable y datos coherentes', () {
      for (final s in todos) {
        expect(s.duracionMin, inInclusiveRange(5, 480), reason: s.nombre);
        // Una cabina es doble: nunca más de dos personas.
        if (s.lugar == Lugar.cabina) expect(s.personasMax, lessThanOrEqualTo(2), reason: s.nombre);
        // Sin precio solo cuando es "según valoración".
        expect(s.precioCentavos == null, s.tipoPrecio == TipoPrecio.segunValoracion, reason: s.nombre);
      }
    });

    test('casos especiales del PDF', () {
      Servicio por(String n) => todos.firstWhere((s) => s.nombre == n);
      expect(por('Danza 4 Manos').terapeutas, 2);
      expect(por('Drenaje Linfático').precioZonaCentavos, 40000);
      expect(por('Masaje Reductivo').precioZonaCentavos, 35000);
      expect(por('Temazcal comunitario').personasMax, 10);
      expect(por('Temazcal comunitario').tipoPrecio, TipoPrecio.porPersona);
      expect(por('Temazcal privado').lugar, Lugar.temazcal);
      expect(por('Esencia en Pareja').personasMax, 2);
    });

    test('solo las 3 duraciones supuestas están por confirmar', () {
      expect(
        todos.where((s) => s.duracionPorConfirmar).map((s) => s.nombre).toSet(),
        {'Dermapen', 'Eliminación de verrugas y lunares', 'Limpia Tradicional Mexicana'},
      );
    });
  });

  group('repositorio', () {
    test('rechaza un nombre repetido aunque cambien mayúsculas o acentos', () async {
      final repo = ServiciosRepositoryFalso();
      final base = (await repo.listar()).firstWhere((s) => s.nombre == 'Reflexología');
      final otro = Servicio(
        id: 'nuevo',
        nombre: 'REFLEXOLOGIA',
        categoria: CategoriaServicio.masajeIndividual,
        duracionMin: 30,
        tipoPrecio: TipoPrecio.fijo,
        precioCentavos: 10000,
      );
      await expectLater(repo.guardar(otro), throwsA(isA<ServicioDuplicado>()));
      // Guardarse a sí mismo (misma id) no es duplicado.
      await repo.guardar(base.copyWith(duracionMin: 40));
      expect((await repo.listar()).firstWhere((s) => s.id == base.id).duracionMin, 40);
    });
  });

  group('pantalla', () {
    Future<ProviderContainer> abrir(WidgetTester t, String correo, String contrasena) async {
      t.view.physicalSize = const Size(1400, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), correo);
      await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), contrasena);
      await t.tap(find.text('Entrar'));
      await t.pumpAndSettle();
      c.read(routerProvider).go('/servicios');
      await t.pumpAndSettle();
      return c;
    }

    testWidgets('recepción consulta pero no puede crear ni editar', (t) async {
      await abrir(t, 'recep', '123');
      expect(find.text('Shiatsu'), findsOneWidget);
      expect(find.text('Nuevo servicio'), findsNothing);
      await t.tap(find.text('Shiatsu'));
      await t.pumpAndSettle();
      expect(find.text('Editar servicio'), findsNothing);
    });

    testWidgets('la búsqueda ignora acentos y el filtro por categoría funciona', (t) async {
      await abrir(t, 'recep', '123');
      await t.enterText(find.widgetWithText(TextFormField, 'Buscar servicio'), 'reflexologia');
      await t.pumpAndSettle();
      expect(find.text('Reflexología'), findsOneWidget);
      expect(find.text('Shiatsu'), findsNothing);

      await t.enterText(find.widgetWithText(TextFormField, 'Buscar servicio'), '');
      await t.tap(find.widgetWithText(ChoiceChip, 'Rituales'));
      await t.pumpAndSettle();
      expect(find.text('Temazcal privado'), findsOneWidget);
      expect(find.text('Shiatsu'), findsNothing);
    });

    testWidgets('el administrador edita la duración y se quita la marca de por confirmar', (t) async {
      final c = await abrir(t, 'admin', '123');
      expect(find.textContaining('3 servicios con duración por confirmar'), findsOneWidget);

      await t.tap(find.widgetWithText(ChoiceChip, 'Faciales y estéticos'));
      await t.pumpAndSettle();
      await t.tap(find.text('Dermapen'));
      await t.pumpAndSettle();
      expect(find.text('Editar servicio'), findsOneWidget);

      await t.enterText(find.widgetWithText(TextFormField, 'Duración (min)'), '45');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();

      final dermapen = c.read(serviciosProvider).requireValue.firstWhere((s) => s.nombre == 'Dermapen');
      expect(dermapen.duracionMin, 45);
      expect(dermapen.duracionPorConfirmar, isFalse);
      expect(find.textContaining('2 servicios con duración por confirmar'), findsOneWidget);
    });

    testWidgets('el administrador crea un servicio y un nombre repetido se avisa', (t) async {
      final c = await abrir(t, 'admin', '123');
      await t.tap(find.text('Nuevo servicio'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Masaje de prueba');
      await t.enterText(find.widgetWithText(TextFormField, 'Precio'), '555');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      final creado = c.read(serviciosProvider).requireValue.firstWhere((s) => s.nombre == 'Masaje de prueba');
      expect(creado.precioCentavos, 55500);
      expect(creado.limpiezaMin, 10);
      // El aviso de "guardado" tarda unos segundos en irse; hasta entonces cubre el botón.
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();

      await t.tap(find.text('Nuevo servicio'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'shiatsu');
      await t.enterText(find.widgetWithText(TextFormField, 'Precio'), '100');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Ya existe un servicio llamado "shiatsu"'), findsOneWidget);
    });

    testWidgets('un precio inválido no deja guardar', (t) async {
      await abrir(t, 'admin', '123');
      await t.tap(find.text('Nuevo servicio'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Algo');
      await t.enterText(find.widgetWithText(TextFormField, 'Precio'), 'mucho');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Monto no válido'), findsOneWidget);
      expect(find.text('Nuevo servicio'), findsWidgets);
    });
  });
}
