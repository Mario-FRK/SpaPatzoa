import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/cabinas/cabinas.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/masajistas/personal.dart';
import 'package:patzoa/features/pagos/movimientos.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';

final _hoy = DateTime(2026, 10, 12, 9);

int _n = 0;
Movimiento _m(
  TipoMovimiento tipo,
  int monto, {
  String reserva = 'r1',
  String nota = '',
  String? anula,
  String? id,
  FormaPago forma = FormaPago.efectivo,
}) => Movimiento(
  id: id ?? 'm${_n++}',
  reservaId: reserva,
  tipo: tipo,
  montoCentavos: monto,
  forma: forma,
  fecha: _hoy,
  registradoPor: 'Recepción',
  nota: nota,
  anulaId: anula,
);

void main() {
  group('estado del cobro', () {
    test('sin pago, anticipo y pagado según lo recibido contra el total', () {
      expect(estadoPago(60000, 0), EstadoPago.sinPago);
      expect(estadoPago(60000, 30000), EstadoPago.anticipo);
      expect(estadoPago(60000, 59999), EstadoPago.anticipo);
      expect(estadoPago(60000, 60000), EstadoPago.pagado);
      expect(estadoPago(60000, 70000), EstadoPago.pagado); // si el total bajó después, sigue pagado
    });

    test('un precio por cotizar (total en cero) nunca aparece como pagado', () {
      expect(estadoPago(0, 0), EstadoPago.sinPago);
      expect(estadoPago(0, 20000), EstadoPago.anticipo);
    });

    test('lo negativo cuenta como sin pago', () {
      expect(estadoPago(60000, -100), EstadoPago.sinPago);
    });

    test('el neto suma con signo y solo de esa reserva', () {
      final movs = [
        _m(TipoMovimiento.anticipo, 30000),
        _m(TipoMovimiento.pago, 20000),
        _m(TipoMovimiento.devolucion, -10000, nota: 'x'),
        _m(TipoMovimiento.pago, 99900, reserva: 'otra'),
      ];
      expect(pagadoNeto(movs, 'r1'), 40000);
      expect(pagadoNeto(movs, 'otra'), 99900);
      expect(pagadoNeto(movs, 'nadie'), 0);
    });
  });

  group('reglas del libro', () {
    String? validar(Movimiento m, {int total = 60000, List<Movimiento> previos = const []}) =>
        validarMovimiento(m, totalCentavos: total, delaReserva: previos);

    test('un anticipo o pago debe ser mayor a cero', () {
      expect(validar(_m(TipoMovimiento.anticipo, 0)), isNotNull);
      expect(validar(_m(TipoMovimiento.pago, -500)), isNotNull);
      expect(validar(_m(TipoMovimiento.anticipo, 30000)), isNull);
    });

    test('no se cobra de más y el mensaje dice cuánto falta', () {
      final previo = [_m(TipoMovimiento.anticipo, 30000)];
      expect(validar(_m(TipoMovimiento.pago, 30000), previos: previo), isNull); // justo el saldo
      final e = validar(_m(TipoMovimiento.pago, 30001), previos: previo);
      expect(e, contains('Excede el saldo'));
      expect(e, contains('\$300'));
    });

    test('con el precio por cotizar no hay tope todavía', () {
      expect(validar(_m(TipoMovimiento.anticipo, 500000), total: 0), isNull);
    });

    test('una devolución lleva monto negativo, motivo y no puede pasar de lo recibido', () {
      final previo = [_m(TipoMovimiento.anticipo, 30000)];
      expect(validar(_m(TipoMovimiento.devolucion, 10000, nota: 'x'), previos: previo), contains('negativo'));
      expect(validar(_m(TipoMovimiento.devolucion, -10000), previos: previo), contains('motivo'));
      expect(validar(_m(TipoMovimiento.devolucion, -30001, nota: 'x'), previos: previo), contains('más de lo recibido'));
      expect(validar(_m(TipoMovimiento.devolucion, -30000, nota: 'Canceló'), previos: previo), isNull);
    });

    test('anular: mismo monto, con motivo, una sola vez, y solo anticipos o pagos', () {
      final original = _m(TipoMovimiento.pago, 30000, id: 'orig');
      final previos = [original];
      // Bien hecha
      expect(validar(_m(TipoMovimiento.anulacion, -30000, anula: 'orig', nota: 'Monto mal capturado'), previos: previos), isNull);
      // Sin motivo
      expect(validar(_m(TipoMovimiento.anulacion, -30000, anula: 'orig'), previos: previos), contains('motivo'));
      // Distinto monto
      expect(validar(_m(TipoMovimiento.anulacion, -20000, anula: 'orig', nota: 'x'), previos: previos), contains('mismo monto'));
      // No existe
      expect(validar(_m(TipoMovimiento.anulacion, -30000, anula: 'fantasma', nota: 'x'), previos: previos), contains('No se encontró'));
      // Ya anulado
      final anulado = [original, _m(TipoMovimiento.anulacion, -30000, anula: 'orig', nota: 'x')];
      expect(validar(_m(TipoMovimiento.anulacion, -30000, anula: 'orig', nota: 'otra vez'), previos: anulado), contains('ya fue anulado'));
      // Una devolución no se anula
      final dev = _m(TipoMovimiento.devolucion, -10000, id: 'dev', nota: 'x');
      expect(
        validar(_m(TipoMovimiento.anulacion, 10000, anula: 'dev', nota: 'x'), previos: [original, dev]),
        contains('Solo se pueden anular'),
      );
    });

    test('no se anula un pago cuyo dinero ya se devolvió', () {
      final original = _m(TipoMovimiento.pago, 30000, id: 'orig');
      final dev = _m(TipoMovimiento.devolucion, -20000, nota: 'x');
      final e = validar(_m(TipoMovimiento.anulacion, -30000, anula: 'orig', nota: 'x'), previos: [original, dev]);
      expect(e, contains('Ya se devolvió'));
    });

    test('una anulación deja el neto como si nada hubiera pasado, con el rastro intacto', () {
      final movs = [
        _m(TipoMovimiento.pago, 30000, id: 'orig'),
        _m(TipoMovimiento.anulacion, -30000, anula: 'orig', nota: 'Error'),
      ];
      expect(pagadoNeto(movs, 'r1'), 0);
      expect(movs.length, 2); // las dos líneas siguen ahí
      expect(estaAnulado(movs, movs.first), isTrue);
      expect(estaAnulado(movs, movs.last), isFalse);
    });
  });

  group('repositorio', () {
    test('rechaza lo inválido sin guardarlo y solo agrega lo válido', () async {
      final repo = MovimientosRepositoryFalso();
      await repo.registrar(_m(TipoMovimiento.anticipo, 30000), totalCentavos: 60000);
      await expectLater(
        repo.registrar(_m(TipoMovimiento.pago, 40000), totalCentavos: 60000),
        throwsA(isA<MovimientoInvalido>().having((e) => e.mensaje, 'mensaje', contains('Excede'))),
      );
      expect((await repo.listar()).length, 1);
    });

    test('no admite dos movimientos con el mismo id', () async {
      final repo = MovimientosRepositoryFalso();
      final m = _m(TipoMovimiento.anticipo, 10000, id: 'x');
      await repo.registrar(m, totalCentavos: 60000);
      await expectLater(repo.registrar(m, totalCentavos: 60000), throwsA(isA<MovimientoInvalido>()));
    });

    test('el libro solo se agrega: la lista devuelta no se puede modificar', () async {
      final repo = MovimientosRepositoryFalso();
      await repo.registrar(_m(TipoMovimiento.anticipo, 10000), totalCentavos: 60000);
      final lista = await repo.listar();
      expect(() => lista.removeLast(), throwsUnsupportedError);
    });

    test('el flujo completo: anticipo, pago final, devolución y anulación', () async {
      final repo = MovimientosRepositoryFalso();
      await repo.registrar(_m(TipoMovimiento.anticipo, 20000, id: 'a'), totalCentavos: 60000);
      await repo.registrar(_m(TipoMovimiento.pago, 40000, id: 'b'), totalCentavos: 60000);
      expect(estadoPago(60000, pagadoNeto(await repo.listar(), 'r1')), EstadoPago.pagado);
      // Se anula el pago final por error de captura...
      await repo.registrar(_m(TipoMovimiento.anulacion, -40000, anula: 'b', nota: 'Era otra reserva'), totalCentavos: 60000);
      expect(estadoPago(60000, pagadoNeto(await repo.listar(), 'r1')), EstadoPago.anticipo);
      // ...y se devuelve el anticipo porque canceló.
      await repo.registrar(_m(TipoMovimiento.devolucion, -20000, nota: 'Canceló con tiempo'), totalCentavos: 60000);
      expect(estadoPago(60000, pagadoNeto(await repo.listar(), 'r1')), EstadoPago.sinPago);
      expect((await repo.listar()).length, 4); // nada se borró
    });
  });

  group('cobros de demostración', () {
    test('se arman sobre las reservas de demostración y todos son válidos', () async {
      final reservas = reservasDemo(
        hoy: _hoy,
        servicios: serviciosIniciales(),
        cabinas: cabinasIniciales(),
        personal: personalInicial(),
        clientes: clientesDemo(_hoy),
      );
      final demo = movimientosDemo(hoy: _hoy, reservas: reservas);
      expect(demo.length, 4);
      final repo = MovimientosRepositoryFalso();
      for (final m in demo) {
        final total = reservas.firstWhere((r) => r.id == m.reservaId).totalCentavos;
        await repo.registrar(m, totalCentavos: total); // lanzaría si algo rompiera las reglas
      }
      final pareja = reservas.firstWhere((r) => r.partidas.first.servicioNombre == 'Esencia en Pareja');
      expect(estadoPago(pareja.totalCentavos, pagadoNeto(demo, pareja.id)), EstadoPago.pagado);
      final relajante = reservas.firstWhere((r) => r.partidas.first.servicioNombre == 'Masaje Relajante');
      expect(estadoPago(relajante.totalCentavos, pagadoNeto(demo, relajante.id)), EstadoPago.anticipo);
    });
  });

  group('carga inicial', () {
    test('dos lecturas a la vez durante la carga reciben la misma lista completa (no una vacía)', () async {
      final repo = MovimientosRepositoryFalso(
        semilla: () async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return [_m(TipoMovimiento.anticipo, 10000), _m(TipoMovimiento.pago, 5000)];
        },
      );
      final resultados = await Future.wait([repo.listar(), repo.listar()]);
      expect(resultados.map((l) => l.length), [2, 2]);
    });
  });
}
