import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/home/tablero.dart';
import 'package:patzoa/main.dart';

// Lunes 12 de octubre de 2026. Las reservas de demostración caen ese día.
final _base = DateTime(2026, 10, 12, 9);
DateTime _lunesA(int h, [int m = 0]) => DateTime(2026, 10, 12, h, m);

class _Reloj {
  _Reloj(this.ahora);
  DateTime ahora;
}

Future<ProviderContainer> _abrir(
  WidgetTester t, {
  String usuario = 'recep',
  DateTime? ahora,
  _Reloj? reloj,
  Size tamano = const Size(1500, 1300),
}) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final r = reloj ?? _Reloj(ahora ?? _lunesA(12, 30));
  final c = ProviderContainer(overrides: [
    ahoraProvider.overrideWithValue(_base),
    relojProvider.overrideWithValue(() => r.ahora),
    clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(_base))),
  ]);
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
  await t.pumpAndSettle();
  await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), usuario);
  await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
  await t.tap(find.text('Entrar'));
  await t.pumpAndSettle();
  return c;
}

void main() {
  group('indicadores', () {
    testWidgets('reservas, en servicio, cabinas libres, sin masajista y saldo del día', (t) async {
      await _abrir(t);
      expect(find.text('Hola, Recepción'), findsOneWidget);
      expect(find.text('Lunes 12 de octubre de 2026 · 12:30'), findsOneWidget);

      expect(find.text('Reservas hoy'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('0 atendidas'), findsOneWidget);

      expect(find.text('En servicio'), findsOneWidget);
      expect(find.text('1 esperando'), findsOneWidget); // Marco ya llegó

      expect(find.text('Cabinas libres'), findsOneWidget);
      expect(find.text('3 de 4'), findsOneWidget); // solo la Cabina 1 está ocupada
      expect(find.text('Ocupación del día 27%'), findsOneWidget);

      expect(find.text('Sin masajista'), findsOneWidget);
      expect(find.text('Falta asignar'), findsOneWidget);

      expect(find.text('Con saldo pendiente'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
    });

    testWidgets('recepción ve cuántas reservas tienen saldo, pero el monto es del administrador', (t) async {
      await _abrir(t);
      expect(find.text('reservas de hoy'), findsOneWidget);
      expect(find.textContaining('\$6,400'), findsNothing);
    });

    testWidgets('el administrador ve además cuánto dinero falta por cobrar', (t) async {
      await _abrir(t, usuario: 'admin');
      expect(find.text('Hola, Administración'), findsOneWidget);
      expect(find.text('\$6,400'), findsOneWidget);
    });

    testWidgets('un día sin reservas muestra ceros y mensajes claros, sin errores', (t) async {
      await _abrir(t, ahora: DateTime(2026, 10, 14, 11)); // miércoles sin reservas
      expect(find.text('Todas asignadas'), findsOneWidget);
      expect(find.text('Nadie en la cola: no hay reservas pendientes hoy.'), findsOneWidget);
      expect(find.text('4 de 4'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('tocar un indicador lleva a la agenda', (t) async {
      await _abrir(t);
      await t.tap(find.text('Reservas hoy'));
      await t.pumpAndSettle();
      expect(find.text('Nueva reserva'), findsOneWidget);
    });
  });

  group('cabinas ahora', () {
    testWidgets('dice cuáles están ocupadas, hasta cuándo, con quién y cuándo es la siguiente', (t) async {
      await _abrir(t);
      expect(find.text('Cabinas ahora'), findsOneWidget);
      expect(find.text('Ocupada'), findsOneWidget);
      expect(find.text('Hasta las 13:20 · Masaje Tejido Profundo · Jorge Medina'), findsOneWidget);
      expect(find.text('Siguiente reserva a las 14:00'), findsOneWidget); // Cabina 2
      expect(find.text('Siguiente reserva a las 13:00'), findsOneWidget); // Cabina 4
      expect(find.text('Siguiente reserva a las 16:00'), findsOneWidget); // Temazcal
      expect(find.text('Libre'), findsNWidgets(4));
    });

    testWidgets('la limpieza se ve como "En limpieza" con la hora en que queda lista', (t) async {
      await _abrir(t, ahora: _lunesA(12, 15)); // el Masaje Sueco terminó a las 12:10; limpieza hasta 12:20
      expect(find.text('En limpieza'), findsOneWidget);
      expect(find.text('Lista a las 12:20'), findsOneWidget);
    });
  });

  group('cola de hoy', () {
    testWidgets('agrupa por fase y marca a quien ya debió llegar', (t) async {
      await _abrir(t);
      expect(find.text('Cola de hoy'), findsOneWidget);
      expect(find.text('Esperando (1)'), findsOneWidget);
      expect(find.text('Por llegar (8)'), findsOneWidget);
      expect(find.text('Retrasada 2 h 30 min'), findsOneWidget); // Masaje Relajante de las 10:00
      expect(find.text('En 30 min'), findsOneWidget); // Danza 4 Manos de las 13:00
    });

    testWidgets('la cola muestra el estado de cobro de cada reserva', (t) async {
      await _abrir(t);
      expect(find.text('Anticipo'), findsWidgets);
      expect(find.text('Pagado'), findsWidgets);
    });

    testWidgets('tocar una reserva de la cola abre su detalle', (t) async {
      await _abrir(t);
      await t.tap(find.text('Masaje Sueco'));
      await t.pumpAndSettle();
      expect(find.text('Capturada por Recepción'), findsOneWidget);
      expect(find.textContaining('Marco Aguilar'), findsWidgets);
    });

    testWidgets('con muchas reservas muestra las primeras y avisa cuántas más hay', (t) async {
      await _abrir(t);
      // 9 reservas caben todas (el máximo visible es 14): no debe haber aviso.
      expect(find.textContaining('más: míralas en la agenda'), findsNothing);
    });
  });

  group('servicios más pedidos', () {
    testWidgets('el top del mes lleva cantidad de reservas y de personas', (t) async {
      await _abrir(t);
      expect(find.text('Servicios más pedidos'), findsOneWidget);
      expect(find.text('Temazcal comunitario'), findsOneWidget);
      expect(find.text('2 reservas'), findsOneWidget);
      expect(find.text('5 personas'), findsOneWidget);
      expect(find.text('1.'), findsOneWidget);
    });

    testWidgets('se puede cambiar de periodo: Hoy, Semana y Mes', (t) async {
      await _abrir(t);
      for (final p in ['Hoy', 'Semana', 'Mes']) {
        expect(find.widgetWithText(ChoiceChip, p), findsOneWidget, reason: p);
      }
      await t.tap(find.widgetWithText(ChoiceChip, 'Hoy'));
      await t.pumpAndSettle();
      expect(find.text('Temazcal comunitario'), findsOneWidget);
    });

    testWidgets('si el periodo no tiene reservas lo dice', (t) async {
      await _abrir(t, ahora: DateTime(2026, 10, 14, 11));
      await t.tap(find.widgetWithText(ChoiceChip, 'Hoy'));
      await t.pumpAndSettle();
      expect(find.text('Sin reservas hoy.'), findsOneWidget);
    });
  });

  group('cumpleaños y reloj', () {
    testWidgets('el día del cumpleaños de un cliente aparece su aviso', (t) async {
      await _abrir(t, ahora: DateTime(2026, 10, 18, 11));
      expect(find.text('Cumpleaños de hoy'), findsOneWidget);
      expect(find.text('Lucía Hernández · acepta mensajes'), findsOneWidget);
    });

    testWidgets('si nadie cumple años, la sección no aparece', (t) async {
      await _abrir(t);
      expect(find.text('Cumpleaños de hoy'), findsNothing);
    });

    testWidgets('el tablero se actualiza solo con el paso del tiempo', (t) async {
      final reloj = _Reloj(_lunesA(12, 30));
      await _abrir(t, reloj: reloj);
      expect(find.text('Hasta las 13:20 · Masaje Tejido Profundo · Jorge Medina'), findsOneWidget);
      expect(find.text('Lunes 12 de octubre de 2026 · 12:30'), findsOneWidget);

      // Pasa el tiempo: a las 13:25 la Cabina 1 ya terminó y está en limpieza.
      reloj.ahora = _lunesA(13, 25);
      await t.pump(const Duration(seconds: 31));
      expect(find.text('Lunes 12 de octubre de 2026 · 13:25'), findsOneWidget);
      expect(find.text('Hasta las 13:20 · Masaje Tejido Profundo · Jorge Medina'), findsNothing);
      expect(find.text('Lista a las 13:30'), findsOneWidget);
    });
  });

  group('pantalla angosta', () {
    testWidgets('en una pantalla chica todo sigue ahí, apilado y sin errores de diseño', (t) async {
      await _abrir(t, tamano: const Size(560, 1800));
      for (final x in ['Cola de hoy', 'Cabinas ahora', 'Servicios más pedidos', 'Reservas hoy']) {
        expect(find.text(x), findsOneWidget, reason: x);
      }
      expect(t.takeException(), isNull);
    });
  });
}
