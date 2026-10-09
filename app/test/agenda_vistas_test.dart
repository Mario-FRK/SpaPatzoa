import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/agenda/agenda_comun.dart';
import 'package:patzoa/features/agenda/agenda_mes.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/servicios/modelos_servicio.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';
import 'package:patzoa/main.dart';

// Lunes 12 de octubre de 2026, 9:00: las reservas de demostración caen ese día.
final _hoy = DateTime(2026, 10, 12, 9);
DateTime _a(int h, [int m = 0]) => DateTime(2026, 10, 12, h, m);

final _catalogo = serviciosIniciales();
Servicio _s(String n) => _catalogo.firstWhere((s) => s.nombre == n);

int _n = 0;
Reserva _r(
  String servicio,
  DateTime inicio, {
  List<String> cabinas = const ['c1'],
  int personas = 1,
  EstadoReserva estado = EstadoReserva.programada,
}) => Reserva(
  id: 'r${_n++}',
  clienteId: 'cli',
  creadaEn: _hoy,
  creadaPor: 'Recepción',
  estado: estado,
  partidas: [Partida.deServicio(_s(servicio), id: 'p${_n++}', inicio: inicio, cabinaIds: cabinas, personas: personas)],
);

PiezaAgenda _pieza(String servicio, DateTime inicio) => PiezaAgenda(_r(servicio, inicio).partidas.first, []);

void main() {
  group('reparto en carriles (reservas a la vez, una al lado de la otra)', () {
    PiezaEnCarril de(List<PiezaEnCarril> xs, PiezaAgenda p) => xs.firstWhere((x) => identical(x.pieza, p));

    test('sin piezas no hay nada que repartir', () {
      expect(repartirCarriles(const []), isEmpty);
    });

    test('dos reservas a la vez se reparten en 2 carriles', () {
      final a = _pieza('Masaje Relajante', _a(10));
      final b = _pieza('Masaje Sueco', _a(10, 30));
      final r = repartirCarriles([a, b]);
      expect((de(r, a).carril, de(r, a).carriles), (0, 2));
      expect((de(r, b).carril, de(r, b).carriles), (1, 2));
    });

    test('una tras otra, sin empalme, cada una ocupa todo el ancho', () {
      final a = _pieza('Shiatsu', _a(10)); // 10:00 a 10:30
      final b = _pieza('Shiatsu', _a(10, 30)); // empieza justo cuando termina la anterior
      final r = repartirCarriles([a, b]);
      expect(r.every((x) => x.carriles == 1 && x.carril == 0), isTrue);
    });

    test('un carril liberado se reutiliza dentro del mismo grupo', () {
      final a = _pieza('Masaje Tejido Profundo', _a(10)); // 10:00 a 11:20
      final b = _pieza('Shiatsu', _a(10, 15)); // 10:15 a 10:45, en carril 1
      final c = _pieza('Shiatsu', _a(10, 45)); // 10:45: el carril 1 ya quedó libre, pero el 0 sigue ocupado
      final r = repartirCarriles([a, b, c]);
      expect(de(r, a).carril, 0);
      expect(de(r, b).carril, 1);
      expect(de(r, c).carril, 1);
      expect(r.every((x) => x.carriles == 2), isTrue); // los tres comparten ancho de 2 carriles
    });

    test('un grupo aparte (a otra hora) no hereda el ancho del anterior', () {
      final a = _pieza('Masaje Relajante', _a(10));
      final b = _pieza('Masaje Sueco', _a(10, 20));
      final sola = _pieza('Shiatsu', _a(15));
      final r = repartirCarriles([sola, b, a]); // desordenadas a propósito
      expect(de(r, sola).carriles, 1);
      expect(de(r, a).carriles, 2);
    });

    test('una reserva muy corta cuenta al menos 30 min para no encimarse al dibujarse', () {
      final corta = PiezaAgenda(
        _r('Shiatsu', _a(10)).partidas.first.copyWith(),
        [],
      ); // 30 min: ya es el mínimo
      final otra = _pieza('Shiatsu', _a(10, 20));
      final r = repartirCarriles([corta, otra]);
      expect(r.every((x) => x.carriles == 2), isTrue);
    });

    test('cuatro a la vez ocupan 4 carriles', () {
      final piezas = [for (var i = 0; i < 4; i++) _pieza('Masaje Relajante', _a(11))];
      final r = repartirCarriles(piezas);
      expect({for (final x in r) x.carril}, {0, 1, 2, 3});
      expect(r.every((x) => x.carriles == 4), isTrue);
    });
  });

  group('sesiones agrupadas', () {
    test('las reservas de una misma sesión de temazcal se juntan; otra hora, no', () {
      final t1 = _r('Temazcal comunitario', _a(16), cabinas: const [], personas: 3);
      final t2 = _r('Temazcal comunitario', _a(16), cabinas: const [], personas: 2);
      final t3 = _r('Temazcal comunitario', _a(18), cabinas: const [], personas: 1);
      final masaje = _r('Shiatsu', _a(16));
      final piezas = agruparPiezas([for (final r in [t1, t2, t3, masaje]) (r, r.partidas.first)]);
      expect(piezas.length, 3);
      final sesion = piezas.firstWhere((x) => x.partida.inicio == _a(16) && x.esSesion);
      expect(sesion.reservas.length, 2);
      expect(sesion.personas, 5);
    });
  });

  group('resumen por día (calendario del mes)', () {
    test('cuenta reservas distintas y minutos de cabina; ignora canceladas y el temazcal', () {
      final reservas = [
        _r('Masaje Relajante', _a(10)), // 55 min
        _r('Esencia en Pareja', _a(12), cabinas: const ['c1', 'c2'], personas: 2), // 60 min x 2 cabinas
        _r('Masaje Sueco', _a(15), estado: EstadoReserva.cancelada), // no cuenta
        _r('Temazcal comunitario', _a(16), cabinas: const [], personas: 4), // cuenta como reserva, no como cabina
        _r('Shiatsu', DateTime(2026, 10, 13, 10)), // otro día
      ];
      final m = resumirPorDia(reservas);
      final lunes = m[DateTime(2026, 10, 12)]!;
      expect(lunes.reservas, 3);
      expect(lunes.minutosCabina, 55 + 120);
      expect(m[DateTime(2026, 10, 13)]!.reservas, 1);
      expect(m[DateTime(2026, 10, 14)], isNull);
    });

    test('la ocupación es minutos usados entre los que ofrecen todas las cabinas en el horario', () {
      // 4 cabinas x 480 min (10:00 a 18:00) = 1920 min disponibles.
      expect(const ResumenDia(minutosCabina: 480).ocupacion(4), closeTo(0.25, 1e-9));
      expect(const ResumenDia(minutosCabina: 0).ocupacion(4), 0);
      expect(const ResumenDia(minutosCabina: 99999).ocupacion(4), 1); // nunca pasa de 100 %
      expect(const ResumenDia(minutosCabina: 100).ocupacion(0), 0); // sin cabinas activas no se divide entre cero
    });
  });

  group('pantalla', () {
    Future<ProviderContainer> abrir(WidgetTester t) async {
      t.view.physicalSize = const Size(1500, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final c = ProviderContainer(overrides: [
        ahoraProvider.overrideWithValue(_hoy),
        clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(_hoy))),
      ]);
      addTearDown(c.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), 'recep');
      await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
      await t.tap(find.text('Entrar'));
      await t.pumpAndSettle();
      c.read(routerProvider).go('/agenda');
      await t.pumpAndSettle();
      return c;
    }

    Future<void> vista(WidgetTester t, String nombre) async {
      // Se toca el texto del segmento: tocar el selector completo daría en su centro, siempre "Semana".
      await t.tap(find.descendant(of: find.byType(SegmentedButton<VistaAgenda>), matching: find.text(nombre)));
      await t.pumpAndSettle();
    }

    testWidgets('el selector tiene Día, Semana y Mes, y arranca en Día', (t) async {
      await abrir(t);
      for (final v in ['Día', 'Semana', 'Mes']) {
        expect(find.text(v), findsOneWidget, reason: v);
      }
      expect(find.text('Cabina 1'), findsOneWidget); // las columnas por cabina son de la vista de día
    });

    testWidgets('semana: una columna por día con sus reservas y el rango en el título', (t) async {
      await abrir(t);
      await vista(t, 'Semana');
      expect(find.text('12 – 18 oct 2026'), findsOneWidget);
      expect(find.text('lun 12'), findsOneWidget);
      expect(find.text('9 reservas'), findsOneWidget); // el lunes
      expect(find.text('mar 13'), findsOneWidget);
      expect(find.text('sáb 17'), findsOneWidget);
      // El domingo está cerrado y sin reservas: no ocupa una columna.
      expect(find.text('dom 18'), findsNothing);
      expect(find.text('Cabina 1'), findsNothing); // no hay columnas por cabina
      expect(find.text('Masaje Relajante'), findsOneWidget);
      expect(find.text('9 reservas en la semana'), findsNothing); // el resumen lleva más texto
      expect(find.textContaining('9 reservas en la semana'), findsOneWidget);
    });

    testWidgets('semana: tocar una reserva abre su detalle y una sesión de temazcal abre la sesión', (t) async {
      await abrir(t);
      await vista(t, 'Semana');
      await t.tap(find.text('Masaje Relajante'));
      await t.pumpAndSettle();
      expect(find.text('Capturada por Recepción'), findsOneWidget);
      await t.tap(find.text('Cerrar'));
      await t.pumpAndSettle();

      await t.tap(find.text('Temazcal comunitario · 5/10'));
      await t.pumpAndSettle();
      expect(find.text('5 de 10 lugares ocupados · quedan 5'), findsOneWidget);
    });

    testWidgets('semana: tocar el encabezado de un día abre ese día', (t) async {
      await abrir(t);
      await vista(t, 'Semana');
      await t.tap(find.text('mar 13'));
      await t.pumpAndSettle();
      expect(find.text('martes 13 de octubre de 2026'), findsOneWidget);
      expect(find.text('Cabina 1'), findsOneWidget); // volvió a la vista de día
      expect(find.text('Sin reservas este día. Toca un horario para agregar una.'), findsOneWidget);
    });

    testWidgets('semana: avanzar y retroceder una semana', (t) async {
      await abrir(t);
      await vista(t, 'Semana');
      await t.tap(find.byTooltip('Semana siguiente'));
      await t.pumpAndSettle();
      expect(find.text('19 – 25 oct 2026'), findsOneWidget);
      expect(find.text('Masaje Relajante'), findsNothing);
      expect(find.textContaining('Sin reservas esta semana'), findsOneWidget);

      await t.tap(find.text('Hoy'));
      await t.pumpAndSettle();
      expect(find.text('12 – 18 oct 2026'), findsOneWidget);
      await t.tap(find.byTooltip('Semana anterior'));
      await t.pumpAndSettle();
      expect(find.text('5 – 11 oct 2026'), findsOneWidget);
    });

    testWidgets('mes: calendario con las reservas de cada día y su ocupación', (t) async {
      await abrir(t);
      await vista(t, 'Mes');
      expect(find.text('Octubre de 2026'), findsOneWidget);
      for (final d in ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom']) {
        expect(find.text(d), findsOneWidget, reason: d);
      }
      expect(find.text('9 reservas'), findsOneWidget); // solo el lunes 12 tiene reservas
      expect(find.textContaining('% cabinas'), findsOneWidget);
      expect(find.textContaining('9 reservas en el mes'), findsOneWidget);
    });

    testWidgets('mes: tocar un día abre su vista de día; avanzar de mes funciona', (t) async {
      await abrir(t);
      await vista(t, 'Mes');
      await t.tap(find.text('9 reservas'));
      await t.pumpAndSettle();
      expect(find.text('lunes 12 de octubre de 2026'), findsOneWidget);
      expect(find.text('Masaje Relajante'), findsOneWidget);

      await vista(t, 'Mes');
      await t.tap(find.byTooltip('Mes siguiente'));
      await t.pumpAndSettle();
      expect(find.text('Noviembre de 2026'), findsOneWidget);
      expect(find.textContaining('Sin reservas este mes'), findsOneWidget);
      await t.tap(find.text('Hoy'));
      await t.pumpAndSettle();
      expect(find.text('Octubre de 2026'), findsOneWidget);
    });

    testWidgets('mes: el 31 no se pierde al pasar a un mes más corto', (t) async {
      await abrir(t);
      await vista(t, 'Mes');
      // Octubre 12 -> noviembre 12 -> ... -> febrero: nunca debe fallar con días inexistentes.
      for (var i = 0; i < 5; i++) {
        await t.tap(find.byTooltip('Mes siguiente'));
        await t.pumpAndSettle();
      }
      expect(find.text('Marzo de 2027'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('cambiar de vista conserva el día de referencia', (t) async {
      await abrir(t);
      await t.tap(find.byTooltip('Día siguiente')); // martes 13
      await t.pumpAndSettle();
      await vista(t, 'Semana');
      expect(find.text('12 – 18 oct 2026'), findsOneWidget); // la semana que contiene el martes 13
      await vista(t, 'Día');
      expect(find.text('martes 13 de octubre de 2026'), findsOneWidget);
    });
  });
}
