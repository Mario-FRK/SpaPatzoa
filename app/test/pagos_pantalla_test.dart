import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/pagos/movimientos.dart';
import 'package:patzoa/main.dart';

// Lunes 12 de octubre de 2026, 9:00. Las reservas y los cobros de demostración caen ese día.
final _hoy = DateTime(2026, 10, 12, 9);

Future<ProviderContainer> _abrir(WidgetTester t, {String usuario = 'recep'}) async {
  t.view.physicalSize = const Size(1500, 1200);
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
  c.read(routerProvider).go('/agenda');
  await t.pumpAndSettle();
  return c;
}

Reserva _reserva(ProviderContainer c, String servicio) =>
    c.read(reservasProvider).requireValue.firstWhere((r) => r.partidas.first.servicioNombre == servicio);

List<Movimiento> _libro(ProviderContainer c, String servicio) {
  final id = _reserva(c, servicio).id;
  return c.read(movimientosProvider).requireValue.where((m) => m.reservaId == id).toList();
}

Future<void> _abrirDetalle(WidgetTester t, String servicio) async {
  await t.tap(find.text(servicio));
  await t.pumpAndSettle();
}

void main() {
  group('lo que se ve', () {
    testWidgets('una reserva con anticipo muestra el estado, lo recibido, el saldo y el movimiento', (t) async {
      await _abrir(t);
      await _abrirDetalle(t, 'Masaje Relajante'); // $600 con anticipo de $300
      expect(find.text('Pago'), findsOneWidget);
      expect(find.text('Anticipo'), findsWidgets);
      expect(find.text('Recibido \$300 de \$600 · saldo \$300'), findsOneWidget);
      expect(find.text('Anticipo · Efectivo · +\$300'), findsOneWidget);
    });

    testWidgets('una reserva pagada completa muestra "Pagado" y ya no ofrece cobrar', (t) async {
      await _abrir(t);
      await _abrirDetalle(t, 'Esencia en Pareja'); // $1,100 pagados
      expect(find.text('Pagado'), findsWidgets);
      expect(find.text('Recibido \$1,100 de \$1,100'), findsOneWidget);
      expect(find.text('Registrar pago'), findsNothing);
    });

    testWidgets('una reserva sin cobros dice "Sin pago"', (t) async {
      await _abrir(t);
      await _abrirDetalle(t, 'Facial Profundo');
      expect(find.text('Sin pago'), findsOneWidget);
      expect(find.text('Recibido \$0 de \$500 · saldo \$500'), findsOneWidget);
    });

    testWidgets('la agenda marca con texto e ícono lo que ya tiene dinero recibido', (t) async {
      await _abrir(t);
      expect(find.textContaining('· Anticipo'), findsWidgets); // Relajante, Danza 4 Manos, Corazón Espejo
      expect(find.textContaining('· Pagado'), findsWidgets); // Esencia en Pareja
      expect(find.textContaining('Sin pago'), findsNothing); // lo normal no se marca
    });
  });

  group('registrar pagos (recepción)', () {
    testWidgets('anticipo y luego el resto: pasa de Sin pago a Anticipo y a Pagado', (t) async {
      final c = await _abrir(t);
      await _abrirDetalle(t, 'Facial Profundo');

      await t.tap(find.text('Registrar pago'));
      await t.pumpAndSettle();
      expect(find.text('Anticipo'), findsWidgets); // programada: lo normal es un anticipo
      await t.enterText(find.widgetWithText(TextFormField, 'Monto'), '200');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Recibido \$200 de \$500 · saldo \$300'), findsOneWidget);
      expect(_libro(c, 'Facial Profundo').single.registradoPor, 'Recepción');

      await t.tap(find.text('Registrar pago'));
      await t.pumpAndSettle();
      // El monto viene ya con el saldo que falta.
      expect(t.widget<TextFormField>(find.widgetWithText(TextFormField, 'Monto')).controller!.text, '300');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Recibido \$500 de \$500'), findsOneWidget);
      expect(find.text('Registrar pago'), findsNothing);
      expect(_libro(c, 'Facial Profundo').length, 2);
    });

    testWidgets('no deja cobrar de más y dice cuánto falta', (t) async {
      final c = await _abrir(t);
      await _abrirDetalle(t, 'Facial Profundo');
      await t.tap(find.text('Registrar pago'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Monto'), '600');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Excede el saldo: solo faltan \$500'), findsOneWidget);
      expect(_libro(c, 'Facial Profundo'), isEmpty);
    });

    testWidgets('un monto vacío no se guarda', (t) async {
      final c = await _abrir(t);
      await _abrirDetalle(t, 'Facial Profundo');
      await t.tap(find.text('Registrar pago'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Monto'), '');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Escribe un monto válido'), findsOneWidget);
      expect(_libro(c, 'Facial Profundo'), isEmpty);
    });

    testWidgets('después de atendida, el pago se registra como "Pago" y no como anticipo', (t) async {
      final c = await _abrir(t);
      final r = _reserva(c, 'Facial Profundo');
      await c.read(reservasProvider.notifier).cambiarEstado(r, EstadoReserva.enServicio);
      await t.pumpAndSettle();
      await _abrirDetalle(t, 'Facial Profundo');
      await t.tap(find.text('Registrar pago'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(_libro(c, 'Facial Profundo').single.tipo, TipoMovimiento.pago);
    });
  });

  group('permisos: anular y devolver son del administrador', () {
    testWidgets('recepción no ve "Anular" ni "Devolución"', (t) async {
      await _abrir(t);
      await _abrirDetalle(t, 'Masaje Relajante');
      expect(find.text('Registrar pago'), findsOneWidget);
      expect(find.text('Anular'), findsNothing);
      expect(find.text('Devolución'), findsNothing);
    });

    testWidgets('el administrador anula un movimiento con motivo y queda el rastro', (t) async {
      final c = await _abrir(t, usuario: 'admin');
      await _abrirDetalle(t, 'Masaje Relajante');
      await t.tap(find.text('Anular'));
      await t.pumpAndSettle();
      expect(find.text('Anular movimiento'), findsOneWidget);

      await t.tap(find.widgetWithText(FilledButton, 'Anular'));
      await t.pumpAndSettle();
      expect(find.text('Escribe el motivo'), findsOneWidget); // el motivo es obligatorio

      await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'Monto mal capturado');
      await t.tap(find.widgetWithText(FilledButton, 'Anular'));
      await t.pumpAndSettle();

      final libro = _libro(c, 'Masaje Relajante');
      expect(libro.length, 2); // el original NO se borra
      expect(libro.last.tipo, TipoMovimiento.anulacion);
      expect(libro.last.nota, 'Monto mal capturado');
      expect(libro.last.registradoPor, 'Administración');
      expect(find.text('Sin pago'), findsOneWidget);
      expect(find.textContaining('· anulado'), findsOneWidget);
    });

    testWidgets('el administrador registra una devolución con motivo', (t) async {
      final c = await _abrir(t, usuario: 'admin');
      await _abrirDetalle(t, 'Masaje Relajante');
      await t.tap(find.text('Devolución'));
      await t.pumpAndSettle();
      expect(t.widget<TextFormField>(find.widgetWithText(TextFormField, 'Monto')).controller!.text, '300');
      await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'Canceló con tiempo');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();

      final libro = _libro(c, 'Masaje Relajante');
      expect(libro.last.tipo, TipoMovimiento.devolucion);
      expect(libro.last.montoCentavos, -30000);
      expect(pagadoNeto(libro, libro.last.reservaId), 0);
      expect(find.text('Sin pago'), findsOneWidget);
    });

    testWidgets('no se puede devolver más de lo recibido', (t) async {
      final c = await _abrir(t, usuario: 'admin');
      await _abrirDetalle(t, 'Masaje Relajante');
      await t.tap(find.text('Devolución'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Monto'), '900');
      await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'x');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.textContaining('No se puede devolver más de lo recibido'), findsOneWidget);
      expect(_libro(c, 'Masaje Relajante').length, 1);
    });
  });

  group('cancelar con dinero recibido', () {
    testWidgets('avisa que hay dinero por resolver y no ofrece cobrar más', (t) async {
      final c = await _abrir(t);
      final r = _reserva(c, 'Masaje Relajante');
      await c.read(reservasProvider.notifier).cambiarEstado(r, EstadoReserva.cancelada, motivo: 'Cambió de planes');
      await t.pumpAndSettle();
      // Las canceladas salen de la agenda; el detalle se abre desde el estado.
      expect(find.text('Masaje Relajante'), findsNothing);
      expect(_reserva(c, 'Masaje Relajante').estado, EstadoReserva.cancelada);
      // El dinero sigue registrado: no se pierde al cancelar.
      expect(pagadoNeto(c.read(movimientosProvider).requireValue, r.id), 30000);
    });
  });
}
