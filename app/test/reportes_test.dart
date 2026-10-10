import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/pagos/movimientos.dart';
import 'package:patzoa/features/reportes/reportes.dart';
import 'package:patzoa/features/servicios/modelos_servicio.dart' show Lugar;
import 'package:patzoa/main.dart';

Partida _p(String id, String serv, DateTime inicio, int centavos, {List<String> cab = const ['c1'], List<String> pers = const ['m1']}) =>
    Partida(
      id: id,
      servicioId: serv,
      servicioNombre: serv,
      inicio: inicio,
      duracionMin: 60,
      limpiezaMin: 10,
      lugar: Lugar.cabina,
      grupal: false,
      capacidad: 1,
      terapeutasRequeridos: 2,
      precioCentavos: centavos,
      cabinaIds: cab,
      personalIds: pers,
    );

Reserva _r(String id, List<Partida> ps, {EstadoReserva e = EstadoReserva.atendida}) => Reserva(
  id: id,
  clienteId: 'cl',
  partidas: ps,
  creadaEn: DateTime(2026, 10, 1),
  creadaPor: 'x',
  estado: e,
);

Movimiento _mov(String rid, int c) => Movimiento(
  id: 'm$rid$c',
  reservaId: rid,
  tipo: TipoMovimiento.pago,
  montoCentavos: c,
  forma: FormaPago.efectivo,
  fecha: DateTime(2026, 10, 5),
  registradoPor: 'x',
);

ResultadoReporte _armar(List<Reserva> rs, FiltroReporte f, [List<Movimiento> movs = const []]) => armarReporte(
  reservas: rs,
  movimientos: movs,
  filtro: f,
  nombreCabina: (id) => 'Cab-$id',
  nombrePersonal: (id) => 'Pers-$id',
);

void main() {
  final d5 = DateTime(2026, 10, 5, 10);
  final d6 = DateTime(2026, 10, 6, 10);
  final f = FiltroReporte(desde: DateTime(2026, 10, 5), hasta: DateTime(2026, 10, 6));

  group('armarReporte', () {
    test('solo cuenta lo atendido', () {
      final r = _armar([
        _r('a', [_p('p1', 'Relajante', d5, 100000)]),
        _r('b', [_p('p2', 'Relajante', d5, 100000)], e: EstadoReserva.cancelada),
        _r('c', [_p('p3', 'Relajante', d5, 100000)], e: EstadoReserva.programada),
        _r('d', [_p('p4', 'Relajante', d5, 100000)], e: EstadoReserva.noAsistio),
      ], f);
      expect(r.servicios, 1);
      expect(r.totalCentavos, 100000);
    });

    test('el rango incluye el día final completo y deja fuera lo de fuera', () {
      final r = _armar([
        _r('a', [_p('p1', 'X', DateTime(2026, 10, 6, 17, 59), 100)]),
        _r('b', [_p('p2', 'X', DateTime(2026, 10, 7, 10), 100)]),
        _r('c', [_p('p3', 'X', DateTime(2026, 10, 4, 10), 100)]),
      ], f);
      expect(r.lineas.map((l) => l.partida.id), ['p1']);
    });

    test('una visita con dos servicios es una visita y dos servicios', () {
      final r = _armar([
        _r('a', [_p('p1', 'Masaje', d5, 100000), _p('p2', 'Facial', d5.add(const Duration(hours: 1)), 50000)]),
      ], f);
      expect((r.visitas, r.servicios, r.totalCentavos), (1, 2, 150000));
    });

    test('el importe de un servicio con dos masajistas se reparte sin perder centavos', () {
      final r = _armar([
        _r('a', [_p('p1', 'Pareja', d5, 100001, pers: ['m1', 'm2'])]),
      ], f);
      expect(r.porPersonal.map((s) => s.centavos).reduce((a, b) => a + b), 100001);
      expect(r.porPersonal.every((s) => s.servicios == 1), isTrue);
    });

    test('con filtro de masajista solo suma su parte y no muestra lo cobrado', () {
      final r = _armar(
        [
          _r('a', [_p('p1', 'Pareja', d5, 100000, pers: ['m1', 'm2'])]),
          _r('b', [_p('p2', 'Otro', d5, 40000, pers: ['m3'])]),
        ],
        FiltroReporte(desde: f.desde, hasta: f.hasta, personalId: 'm2'),
        [_mov('a', 100000)],
      );
      expect(r.servicios, 1);
      expect(r.porPersonal.single.nombre, 'Pers-m2');
      expect(r.porPersonal.single.centavos, 50000);
      expect(r.cobradoCentavos, isNull);
    });

    test('sin asignar y temazcal se agrupan aparte', () {
      final t = Partida(
        id: 'pt',
        servicioId: 'tz',
        servicioNombre: 'Temazcal',
        inicio: d5,
        duracionMin: 90,
        limpiezaMin: 0,
        lugar: Lugar.temazcal,
        grupal: true,
        capacidad: 10,
        terapeutasRequeridos: 1,
        precioCentavos: 20000,
      );
      final r = _armar([_r('a', [t])], f);
      expect(r.porPersonal.single.nombre, 'Sin asignar');
      expect(r.porCabina.single.nombre, 'Temazcal');
    });

    test('cobrado y por cobrar, con cobros netos', () {
      final r = _armar(
        [
          _r('a', [_p('p1', 'X', d5, 100000)]),
          _r('b', [_p('p2', 'X', d6, 50000)]),
        ],
        f,
        [_mov('a', 100000), _mov('b', 20000), _mov('b', -5000)],
      );
      expect(r.totalCentavos, 150000);
      expect(r.cobradoCentavos, 115000);
      expect(r.porCobrarCentavos, 35000);
    });
  });

  testWidgets('pantalla: solo la administradora entra y ve el reporte', (t) async {
    t.view.physicalSize = const Size(1500, 1300);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final base = DateTime(2026, 10, 12, 9);
    final c = ProviderContainer(overrides: [
      ahoraProvider.overrideWithValue(base),
      clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(base))),
    ]);
    addTearDown(c.dispose);
    await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), 'admin');
    await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Reportes').first);
    await t.pumpAndSettle();
    expect(find.text('Servicios atendidos'), findsOneWidget);
    expect(find.text('Desde'), findsOneWidget);
    // Hoy nada está atendido todavía: el reporte lo dice en vez de mostrar ceros engañosos.
    expect(find.text('No hay servicios atendidos en ese rango con esos filtros.'), findsOneWidget);
  });

  group('periodos de la gráfica', () {
    test('rango corto: una barra por día, incluso los vacíos', () {
      final r = _armar([
        _r('a', [_p('p1', 'X', d5, 100000)]),
        _r('b', [_p('p2', 'X', d5.add(const Duration(hours: 2)), 50000)]),
      ], FiltroReporte(desde: DateTime(2026, 10, 4), hasta: DateTime(2026, 10, 7)));
      expect(r.agrupacion, Agrupacion.dia);
      expect(r.periodos.map((p) => p.centavos), [0, 150000, 0, 0]);
      expect(r.periodos[1].servicios, 2);
    });

    test('la agrupación cambia con lo largo del rango', () {
      expect(agrupacionPara(DateTime(2026, 10, 1), DateTime(2026, 11, 14)), Agrupacion.dia); // 45 días
      expect(agrupacionPara(DateTime(2026, 10, 1), DateTime(2026, 11, 15)), Agrupacion.semana); // 46 días
      expect(agrupacionPara(DateTime(2026, 1, 1), DateTime(2026, 12, 31)), Agrupacion.mes);
    });

    test('por semana: la primera y la última pueden ser parciales y todo suma lo mismo', () {
      final desde = DateTime(2026, 9, 2); // miércoles
      final hasta = DateTime(2026, 11, 10); // martes
      final lineas = [
        for (final dia in [DateTime(2026, 9, 2, 10), DateTime(2026, 9, 7, 10), DateTime(2026, 10, 31, 10), DateTime(2026, 11, 10, 10)])
          _r('r${dia.millisecondsSinceEpoch}', [_p('p${dia.millisecondsSinceEpoch}', 'X', dia, 10000)]),
      ];
      final r = _armar(lineas, FiltroReporte(desde: desde, hasta: hasta));
      expect(r.agrupacion, Agrupacion.semana);
      expect(r.periodos.first.desde, desde);
      expect(r.periodos.first.hasta, DateTime(2026, 9, 6)); // domingo
      expect(r.periodos.last.hasta, hasta);
      expect(r.periodos.fold<int>(0, (a, p) => a + p.centavos), r.totalCentavos);
      // Sin huecos ni traslapes: cada periodo empieza el día siguiente al anterior.
      for (var k = 1; k < r.periodos.length; k++) {
        expect(r.periodos[k].desde, DateTime(r.periodos[k - 1].hasta.year, r.periodos[k - 1].hasta.month, r.periodos[k - 1].hasta.day + 1));
      }
    });

    test('por mes', () {
      final r = _armar([
        _r('a', [_p('p1', 'X', DateTime(2026, 2, 10, 10), 100)]),
        _r('b', [_p('p2', 'X', DateTime(2026, 5, 20, 10), 200)]),
      ], FiltroReporte(desde: DateTime(2026, 1, 1), hasta: DateTime(2026, 12, 31)));
      expect(r.periodos.length, 12);
      expect(r.periodos[1].centavos, 100);
      expect(r.periodos[4].centavos, 200);
      expect(r.periodos.first.hasta, DateTime(2026, 1, 31));
    });
  });

  testWidgets('pantalla: gráfica con barras, valor al tocar y desglose con proporción', (t) async {
    t.view.physicalSize = const Size(1500, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final base = DateTime(2026, 10, 12, 9);
    final c = ProviderContainer(overrides: [
      ahoraProvider.overrideWithValue(base),
      clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(base))),
      reservasRepositoryProvider.overrideWithValue(ReservasRepositoryFalso(iniciales: [
        _r('a', [_p('p1', 'Relajante', DateTime(2026, 10, 5, 10), 100000)]),
        _r('b', [_p('p2', 'Facial', DateTime(2026, 10, 5, 12), 50000, cab: ['c2'], pers: ['m2'])]),
        _r('c', [_p('p3', 'Relajante', DateTime(2026, 10, 9, 10), 100000)]),
      ])),
    ]);
    addTearDown(c.dispose);
    await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), 'admin');
    await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Reportes').first);
    await t.pumpAndSettle();

    expect(find.text('Ingresos por día'), findsOneWidget);
    // Del 1 al 12 de octubre: 12 barras.
    expect(find.byKey(const ValueKey('barra-11')), findsOneWidget);
    expect(find.byKey(const ValueKey('barra-12')), findsNothing);
    expect(find.text('Máximo \$1,500 por día'), findsOneWidget);
    expect(find.text('3 servicios atendidos'.split(' ').first), findsWidgets); // el KPI de servicios
    // Al tocar la barra del 5 de octubre sale su valor exacto.
    await t.tap(find.byKey(const ValueKey('barra-4')));
    await t.pumpAndSettle();
    expect(find.text('5 oct: 2 servicios · \$1,500'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
