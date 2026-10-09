import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/cabinas/cabinas.dart';
import 'package:patzoa/features/masajistas/personal.dart';
import 'package:patzoa/main.dart';

Future<ProviderContainer> _abrir(WidgetTester t, String correo, String clave, String ruta) async {
  t.view.physicalSize = const Size(1400, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = ProviderContainer();
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
  await t.pumpAndSettle();
  await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), correo);
  await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), clave);
  await t.tap(find.text('Entrar'));
  await t.pumpAndSettle();
  c.read(routerProvider).go(ruta);
  await t.pumpAndSettle();
  return c;
}

void main() {
  group('datos de partida', () {
    test('4 cabinas numeradas, todas dobles', () {
      final c = cabinasIniciales();
      expect(c.map((x) => x.nombre), ['Cabina 1', 'Cabina 2', 'Cabina 3', 'Cabina 4']);
      expect(c.every((x) => x.activa && x.notas == 'Cabina doble'), isTrue);
    });

    test('5 masajistas y 1 temazcalero de prueba', () {
      final p = personalInicial();
      expect(p.where((x) => x.tipo == TipoPersonal.masajista).length, 5);
      expect(p.where((x) => x.tipo == TipoPersonal.temazcalero).length, 1);
      expect(p.map((x) => x.nombre).toSet().length, 6);
    });

    test('los repositorios rechazan nombres repetidos sin importar acentos o mayúsculas', () async {
      final cab = CabinasRepositoryFalso();
      await expectLater(
        cab.guardar(const Cabina(id: 'otra', nombre: 'CABINA 1')),
        throwsA(isA<CabinaDuplicada>()),
      );
      final per = PersonalRepositoryFalso();
      await expectLater(
        per.guardar(const Personal(id: 'otra', nombre: 'ana torres')),
        throwsA(isA<PersonalDuplicado>()),
      );
    });
  });

  group('cabinas (pantalla)', () {
    testWidgets('recepción ve las 4 cabinas pero no puede crear ni editar', (t) async {
      await _abrir(t, 'recep', '123', '/cabinas');
      for (var i = 1; i <= 4; i++) {
        expect(find.text('Cabina $i'), findsOneWidget);
      }
      expect(find.text('Nueva cabina'), findsNothing);
      await t.tap(find.text('Cabina 1'));
      await t.pumpAndSettle();
      expect(find.text('Editar cabina'), findsNothing);
      // La foto aún no existe: hay un aviso general, pero el nombre de archivo es solo del administrador.
      expect(find.text('cabina-1.jpg'), findsNothing);
    });

    testWidgets('el administrador ve qué foto falta, crea y desactiva una cabina', (t) async {
      final c = await _abrir(t, 'admin', '123', '/cabinas');
      expect(find.text('4 cabinas sin foto (pendiente).'), findsOneWidget);
      expect(find.text('cabina-1.jpg'), findsOneWidget);

      await t.tap(find.text('Nueva cabina'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Cabina 5');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(c.read(cabinasProvider).requireValue.length, 5);

      // Desactivar la 5: deja de contar como pendiente y desaparece de la lista.
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await t.tap(find.text('Cabina 5'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch));
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(c.read(cabinasProvider).requireValue.last.activa, isFalse);
      expect(find.text('Cabina 5'), findsNothing);
      expect(find.text('4 cabinas sin foto (pendiente).'), findsOneWidget);
    });
  });

  group('masajistas (pantalla)', () {
    testWidgets('recepción ve al equipo, filtra por puesto y no puede editar', (t) async {
      await _abrir(t, 'recep', '123', '/masajistas');
      expect(find.text('Ana Torres'), findsOneWidget);
      expect(find.text('Fernando Cuevas'), findsOneWidget);
      expect(find.text('Nueva persona'), findsNothing);

      await t.tap(find.widgetWithText(ChoiceChip, 'Temazcalero'));
      await t.pumpAndSettle();
      expect(find.text('Fernando Cuevas'), findsOneWidget);
      expect(find.text('Ana Torres'), findsNothing);

      await t.tap(find.text('Fernando Cuevas'));
      await t.pumpAndSettle();
      expect(find.text('Editar persona'), findsNothing);
    });

    testWidgets('la búsqueda ignora acentos y las iniciales reemplazan la foto que falta', (t) async {
      await _abrir(t, 'recep', '123', '/masajistas');
      expect(find.text('AT'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextFormField, 'Buscar por nombre'), 'BEATRIZ');
      await t.pumpAndSettle();
      expect(find.text('Beatriz Salgado'), findsOneWidget);
      expect(find.text('Ana Torres'), findsNothing);
    });

    testWidgets('el administrador agrega una persona y desactiva a otra', (t) async {
      final c = await _abrir(t, 'admin', '123', '/masajistas');
      expect(find.text('6 personas sin foto (pendiente).'), findsOneWidget);

      await t.tap(find.text('Nueva persona'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Gabriela Mena');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      final nueva = c.read(personalProvider).requireValue.last;
      expect(nueva.nombre, 'Gabriela Mena');
      expect(nueva.tipo, TipoPersonal.masajista);

      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await t.tap(find.text('Ana Torres'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch));
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Ana Torres'), findsNothing);
      await t.tap(find.widgetWithText(FilterChip, 'Ver inactivos'));
      await t.pumpAndSettle();
      expect(find.text('Ana Torres'), findsOneWidget);
    });
  });
}
