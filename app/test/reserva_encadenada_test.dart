import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/avisos/aviso_cliente.dart';
import 'package:patzoa/features/avisos/aviso_dialogo.dart';
import 'package:patzoa/features/cabinas/cabinas.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/home/tablero.dart';
import 'package:patzoa/features/masajistas/personal.dart';
import 'package:patzoa/features/servicios/servicios_repository.dart';
import 'package:patzoa/main.dart';

// Lunes 12 de octubre de 2026, 9:00. Las reservas de demostración caen ese día.
final _hoy = DateTime(2026, 10, 12, 9);
DateTime _a(int h, [int m = 0]) => DateTime(2026, 10, 12, h, m);

Future<ProviderContainer> _abrir(WidgetTester t, {String usuario = 'recep', DateTime? ahora}) async {
  t.view.physicalSize = const Size(1500, 1500);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = ProviderContainer(overrides: [
    ahoraProvider.overrideWithValue(_hoy),
    relojProvider.overrideWithValue(() => ahora ?? _a(9)),
    clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(_hoy))),
    avisoVistaPreviaProvider.overrideWithValue(false),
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

/// Una visita de DOS servicios para el cliente [cliente]: [a] y luego [b], seguidos, en la cabina [cabina].
Future<Reserva> _visita(
  ProviderContainer c, {
  String a = 'Reflexología',
  String b = 'Facial Básico',
  int cabina = 4,
  String cliente = 'Ricardo Solís',
  int hora = 10,
}) async {
  final servicios = await c.read(serviciosProvider.future);
  final cabinas = await c.read(cabinasProvider.future);
  final clientes = await c.read(clientesProvider.future);
  final sa = servicios.firstWhere((s) => s.nombre == a);
  final sb = servicios.firstWhere((s) => s.nombre == b);
  final ini = _a(hora);
  final cab = [cabinas[cabina - 1].id];
  final r = Reserva(
    id: 'visita-$a-$b',
    clienteId: clientes.firstWhere((x) => x.nombre == cliente).id,
    creadaEn: _hoy,
    creadaPor: 'Recepción',
    partidas: [
      Partida.deServicio(sa, id: 'pa-$a', inicio: ini, cabinaIds: cab),
      Partida.deServicio(sb, id: 'pb-$b', inicio: ini.add(Duration(minutes: sa.duracionMin)), cabinaIds: cab),
    ],
  );
  await c.read(reservasProvider.notifier).guardar(r);
  return r;
}

Reserva _buscar(ProviderContainer c, bool Function(Reserva) donde) => c.read(reservasProvider).requireValue.firstWhere(donde);

/// Elige un servicio en el selector (la lista es larga y se arma por demanda: se filtra escribiendo).
Future<void> _elegir(WidgetTester t, String servicio) async {
  await t.enterText(find.widgetWithText(TextFormField, 'Buscar servicio'), servicio);
  await t.pumpAndSettle();
  await t.tap(find.descendant(of: find.byType(Card), matching: find.text(servicio)));
  await t.pumpAndSettle();
}

/// Llena una visita nueva con el primer servicio, el cliente, la hora y la cabina 2.
Future<void> _primerServicio(WidgetTester t, String servicio, String hora, {String cabina = 'Cabina 2 (libre)'}) async {
  await t.tap(find.text('Nueva reserva'));
  await t.pumpAndSettle();
  await t.tap(find.text('Elegir servicio'));
  await t.pumpAndSettle();
  await _elegir(t, servicio);
  await t.enterText(find.widgetWithText(TextFormField, 'Cliente: buscar por nombre o teléfono'), 'lucia');
  await t.pumpAndSettle();
  await t.tap(find.descendant(of: find.byType(AlertDialog).last, matching: find.text('Lucía Hernández')));
  await t.pumpAndSettle();
  await t.enterText(find.widgetWithText(TextFormField, 'Hora'), hora);
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('cab1-null')));
  await t.pumpAndSettle();
  await t.tap(find.text(cabina).last);
  await t.pumpAndSettle();
}

Future<void> _agregarServicio(WidgetTester t, String servicio) async {
  await t.ensureVisible(find.text('Agregar otro servicio'));
  await t.tap(find.text('Agregar otro servicio'));
  await t.pumpAndSettle();
  await _elegir(t, servicio);
}

void main() {
  group('formulario: varios servicios seguidos', () {
    testWidgets('se crea una visita con dos servicios, el segundo justo al terminar el primero y en la misma cabina', (t) async {
      final c = await _abrir(t);
      await _primerServicio(t, 'Masaje Relajante', '1500');
      await _agregarServicio(t, 'Facial Profundo');

      expect(find.text('Servicio 2'), findsOneWidget);
      expect(find.text('Empieza a las 15:55'), findsOneWidget); // 15:00 + 55 min
      expect(find.text('Cabina 2 (libre)'), findsNWidgets(2)); // la cabina se queda como estaba
      expect(find.text('Total: \$1,100'), findsOneWidget); // 600 + 500

      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      final r = _buscar(c, (r) => r.partidas.length == 2);
      expect(r.partidas.map((p) => p.servicioNombre), ['Masaje Relajante', 'Facial Profundo']);
      expect(r.partidas[0].inicio, _a(15));
      expect(r.partidas[1].inicio, _a(15, 55));
      expect(r.partidas[0].cabinaIds, r.partidas[1].cabinaIds);
      expect(r.totalCentavos, 110000);
      expect(r.creadaPor, 'Recepción');
    });

    testWidgets('una pausa entre servicios mueve el segundo', (t) async {
      final c = await _abrir(t);
      await _primerServicio(t, 'Masaje Relajante', '1500');
      await _agregarServicio(t, 'Facial Profundo');
      await t.tap(find.byWidgetPredicate((w) => w.key is ValueKey && (w.key as ValueKey).value.toString().startsWith('f2-pausa-')));
      await t.pumpAndSettle();
      await t.tap(find.text('10 min').last);
      await t.pumpAndSettle();
      expect(find.text('Empieza a las 16:05'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(_buscar(c, (r) => r.partidas.length == 2).partidas[1].inicio, _a(16, 5));
    });

    testWidgets('si el primero se mueve, toda la visita se mueve con él', (t) async {
      final c = await _abrir(t);
      await _primerServicio(t, 'Masaje Relajante', '1500');
      await _agregarServicio(t, 'Facial Profundo');
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1600');
      await t.pumpAndSettle();
      expect(find.text('Empieza a las 16:55'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      final r = _buscar(c, (r) => r.partidas.length == 2);
      expect([r.partidas[0].inicio, r.partidas[1].inicio], [_a(16), _a(16, 55)]);
    });

    testWidgets('si el segundo servicio choca con otra reserva, se marca con su número y no se guarda', (t) async {
      final c = await _abrir(t);
      // Shiatsu 11:45 a 12:15 en la Cabina 2 (libre); el facial empezaría a las 12:15.
      await _primerServicio(t, 'Shiatsu', '1145');
      await _agregarServicio(t, 'Facial Profundo');
      // Se pasa el segundo servicio a la Cabina 1, donde el Masaje Tejido Profundo ocupa de 12:00 a 13:30.
      await t.tap(find.byWidgetPredicate((w) => w.key is ValueKey && (w.key as ValueKey).value.toString().startsWith('f2-cab1-')));
      await t.pumpAndSettle();
      await t.tap(find.text('Cabina 1 (ocupada)').last);
      await t.pumpAndSettle();
      expect(find.textContaining('Servicio 2: Cabina 1 está ocupada'), findsOneWidget);

      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Corrige los conflictos marcados antes de guardar'), findsOneWidget);
      expect(c.read(reservasProvider).requireValue.length, 9);
    });

    testWidgets('un servicio agregado se puede quitar antes de guardar', (t) async {
      await _abrir(t);
      await _primerServicio(t, 'Masaje Relajante', '1500');
      await _agregarServicio(t, 'Facial Profundo');
      expect(find.text('Servicio 2'), findsOneWidget);
      await t.tap(find.byTooltip('Quitar el servicio 2'));
      await t.pumpAndSettle();
      expect(find.text('Servicio 2'), findsNothing);
      expect(find.text('Total: \$600'), findsOneWidget);
    });

    testWidgets('con tres servicios las horas se encadenan una tras otra', (t) async {
      final c = await _abrir(t);
      await _primerServicio(t, 'Shiatsu', '1500'); // 30 min
      await _agregarServicio(t, 'Facial Básico'); // 30 min
      await _agregarServicio(t, 'Reflexología'); // 35 min
      expect(find.text('Empieza a las 15:30'), findsOneWidget);
      expect(find.text('Empieza a las 16:00'), findsOneWidget);
      expect(find.text('Total: \$1,150'), findsOneWidget); // 350 + 350 + 450
      await t.ensureVisible(find.text('Guardar'));
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(_buscar(c, (r) => r.partidas.length == 3).partidas.map((p) => p.inicio), [_a(15), _a(15, 30), _a(16)]);
    });

    testWidgets('sin elegir el servicio de una fila agregada no se guarda', (t) async {
      final c = await _abrir(t);
      await _primerServicio(t, 'Masaje Relajante', '1500');
      await t.ensureVisible(find.text('Agregar otro servicio'));
      await t.tap(find.text('Agregar otro servicio'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancelar').last); // se cierra el selector sin elegir (el de arriba)
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(c.read(reservasProvider).requireValue.where((r) => r.partidas.length > 1), isEmpty);
    });
  });

  group('editar una visita', () {
    testWidgets('se le puede agregar un servicio a una reserva que ya existe; el original no cambia', (t) async {
      final c = await _abrir(t);
      final antes = _buscar(c, (r) => r.partidas.first.servicioNombre == 'Masaje Relajante');
      await t.tap(find.text('Masaje Relajante'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mover o editar'));
      await t.pumpAndSettle();
      await _agregarServicio(t, 'Shiatsu');
      expect(find.text('Empieza a las 10:55'), findsOneWidget);
      expect(find.text('Total: \$950'), findsOneWidget); // 600 + 350

      await t.ensureVisible(find.text('Guardar'));
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      final despues = _buscar(c, (r) => r.id == antes.id);
      expect(despues.partidas.length, 2);
      expect(despues.partidas[0].id, antes.partidas[0].id); // el servicio de siempre conserva su identidad
      expect(despues.partidas[0].precioCentavos, antes.partidas[0].precioCentavos);
      expect(despues.partidas[1].servicioNombre, 'Shiatsu');
      expect(despues.partidas[1].inicio, _a(10, 55));
      expect(despues.partidas[1].cabinaIds, antes.partidas[0].cabinaIds);
      expect(despues.totalCentavos, 95000);
    });

    testWidgets('un servicio ya guardado no se puede quitar ni cambiar', (t) async {
      final c = await _abrir(t);
      await _visita(c);
      await t.pumpAndSettle();
      await t.tap(find.text('Reflexología'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mover o editar'));
      await t.pumpAndSettle();
      expect(find.text('Servicio 2'), findsOneWidget);
      expect(find.byTooltip('Quitar el servicio 2'), findsNothing);
      // El texto "Facial Básico" ya no es una tarjeta que se pueda tocar para cambiarla.
      expect(find.byIcon(Icons.swap_horiz), findsNothing);
    });

    testWidgets('mover la visita desde el formulario mueve los dos servicios', (t) async {
      final c = await _abrir(t);
      final v = await _visita(c);
      await t.pumpAndSettle();
      await t.tap(find.text('Reflexología'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mover o editar'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1130');
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Guardar'));
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      final r = _buscar(c, (x) => x.id == v.id);
      expect([r.partidas[0].inicio, r.partidas[1].inicio], [_a(11, 30), _a(12, 5)]);
    });
  });

  group('detalle de una visita con varios servicios', () {
    testWidgets('lista cada servicio con su hora, el total y una plaza de masajista por servicio', (t) async {
      final c = await _abrir(t);
      await _visita(c);
      await t.pumpAndSettle();
      await t.tap(find.text('Reflexología'));
      await t.pumpAndSettle();
      expect(find.text('Reflexología + Facial Básico'), findsOneWidget);
      expect(find.text('1. Reflexología'), findsOneWidget);
      expect(find.text('2. Facial Básico'), findsOneWidget);
      expect(find.text('10:00 a 10:35'), findsOneWidget);
      expect(find.text('10:35 a 11:05'), findsOneWidget);
      expect(find.text('Total \$800'), findsOneWidget);
      expect(find.text('Masajista · Reflexología'), findsOneWidget);
      expect(find.text('Masajista · Facial Básico'), findsOneWidget);
    });

    testWidgets('asignar masajista al segundo servicio no toca al primero', (t) async {
      final c = await _abrir(t);
      final v = await _visita(c);
      await t.pumpAndSettle();
      await t.tap(find.text('Reflexología'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('asignar-p1-0-null')));
      await t.pumpAndSettle();
      await t.tap(find.text('Beatriz Salgado').last);
      await t.pumpAndSettle();
      final beatriz = c.read(personalProvider).requireValue.firstWhere((p) => p.nombre == 'Beatriz Salgado');
      final r = _buscar(c, (x) => x.id == v.id);
      expect(r.partidas[0].personalIds, isEmpty);
      expect(r.partidas[1].personalIds, [beatriz.id]);
    });

    testWidgets('cancelar la visita libera TODOS sus servicios de la agenda', (t) async {
      final c = await _abrir(t);
      await _visita(c);
      await t.pumpAndSettle();
      expect(find.text('Reflexología'), findsOneWidget);
      expect(find.text('Facial Básico'), findsOneWidget);
      await t.tap(find.text('Reflexología'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'Cambió de planes');
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar reserva'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cerrar'));
      await t.pumpAndSettle();
      expect(find.text('Reflexología'), findsNothing);
      expect(find.text('Facial Básico'), findsNothing);
    });
  });

  group('agenda', () {
    testWidgets('cada bloque de la visita dice cuál es: "1 de 2" y "2 de 2"', (t) async {
      final c = await _abrir(t);
      await _visita(c);
      await t.pumpAndSettle();
      expect(find.textContaining('Ricardo Solís · 1 de 2'), findsOneWidget);
      expect(find.textContaining('Ricardo Solís · 2 de 2'), findsOneWidget);
      // Las reservas de un solo servicio no llevan marca.
      expect(find.textContaining('Lucía Hernández · 1 de'), findsNothing);
    });

    testWidgets('si el segundo servicio va en otra cabina, aparece en la columna de esa cabina', (t) async {
      final c = await _abrir(t);
      final servicios = await c.read(serviciosProvider.future);
      final cabinas = await c.read(cabinasProvider.future);
      final clientes = await c.read(clientesProvider.future);
      final a = servicios.firstWhere((s) => s.nombre == 'Reflexología');
      final b = servicios.firstWhere((s) => s.nombre == 'Facial Básico');
      // Reflexología en la Cabina 1 (14:30 a 15:05) y luego el facial en la Cabina 2 (15:05 a 15:35).
      await c.read(reservasProvider.notifier).guardar(
        Reserva(
          id: 'dos-cabinas',
          clienteId: clientes.first.id,
          creadaEn: _hoy,
          creadaPor: 'Recepción',
          partidas: [
            Partida.deServicio(a, id: 'p1', inicio: _a(14, 30), cabinaIds: [cabinas[0].id]),
            Partida.deServicio(b, id: 'p2', inicio: _a(15, 5), cabinaIds: [cabinas[1].id]),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Reflexología'), findsOneWidget);
      expect(find.text('Facial Básico'), findsOneWidget);
      expect(find.textContaining('Lucía Hernández · 1 de 2'), findsOneWidget);
      expect(find.textContaining('Lucía Hernández · 2 de 2'), findsOneWidget);
    });
  });

  group('tablero', () {
    testWidgets('una visita de varios servicios hace UN lugar en la cola: "+ 1 más"', (t) async {
      final c = await _abrir(t);
      await _visita(c);
      await t.tap(find.text('Inicio'));
      await t.pumpAndSettle();
      expect(find.text('Reflexología + 1 más'), findsOneWidget);
      // El facial no hace una fila aparte en la cola (aunque sí cuenta en "servicios más pedidos").
      expect(find.text('Facial Básico + 1 más'), findsNothing);
      expect(find.textContaining('Por llegar (9)'), findsOneWidget); // 8 de demostración + la visita, una sola vez
    });

    testWidgets('las reservas del día cuentan la visita una sola vez', (t) async {
      final c = await _abrir(t);
      await _visita(c);
      await t.tap(find.text('Inicio'));
      await t.pumpAndSettle();
      expect(find.text('10'), findsOneWidget); // 9 de demostración + 1 visita
    });
  });

  group('aviso al cliente con varios servicios', () {
    final dos = DatosAviso(
      cliente: 'Ricardo Solís',
      servicio: 'Reflexología',
      inicio: _a(10),
      duracionMin: 35,
      lugar: 'Cabina 4',
      adicionales: [
        LineaAviso(servicio: 'Facial Básico', inicio: _a(10, 35), duracionMin: 30, lugar: 'Cabina 4'),
      ],
    );

    test('el mensaje pone la fecha una vez y cada servicio con su hora', () {
      final m = mensajeAviso(dos, TipoAviso.confirmacion);
      expect(m, contains('Buen día, Ricardo. Le confirmamos su cita en Patzoa'));
      expect(m, contains('• Lunes 12 de octubre de 2026\n'));
      expect(m, contains('• 10:00 horas: Reflexología (35 min) · Cabina 4'));
      expect(m, contains('• 10:35 horas: Facial Básico (30 min) · Cabina 4'));
      expect('Lunes 12 de octubre de 2026'.allMatches(m).length, 1);
    });

    test('con un solo servicio el mensaje sigue siendo el de siempre', () {
      final uno = DatosAviso(cliente: 'Ricardo Solís', servicio: 'Reflexología', inicio: _a(10), duracionMin: 35, lugar: 'Cabina 4');
      final m = mensajeAviso(uno, TipoAviso.confirmacion);
      expect(m, contains('• Reflexología\n'));
      expect(m, contains('• Lunes 12 de octubre de 2026, 10:00 horas\n'));
      expect(m, contains('• Cabina 4\n'));
    });

    test('sigue sin llevar dinero ni nada clínico', () {
      final m = mensajeAviso(dos, TipoAviso.recordatorio).toLowerCase();
      for (final x in ['\$', 'anticipo', 'saldo', 'precio', 'pagado', 'cobro']) {
        expect(m.contains(x), isFalse, reason: x);
      }
    });

    test('el PDF lista los dos servicios con su hora y no se rompe con fotos faltantes o dañadas', () async {
      final pdf = await generarAvisoPdf(
        dos,
        TipoAviso.confirmacion,
        comprimir: false,
        fotosServicios: [null, null],
      );
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      final t = RegExp(r'\[\((.*?)\)\]TJ').allMatches(String.fromCharCodes(pdf)).map((m) => m.group(1)!).join(' ');
      expect(t, contains('SU VISITA'));
      expect(t, contains('Reflexolog'));
      expect(t, contains('Facial B'));
      expect(t, contains('10:00 horas'));
      expect(t, contains('10:35 horas'));
      expect(t.toLowerCase().contains('\$'), isFalse);
    });

    testWidgets('desde el detalle, el aviso de una visita menciona los dos servicios', (t) async {
      final c = await _abrir(t);
      await _visita(c);
      await t.pumpAndSettle();
      await t.tap(find.text('Reflexología'));
      await t.pumpAndSettle();
      await t.tap(find.text('Aviso al cliente'));
      await t.pumpAndSettle();
      final aviso = find.byType(AlertDialog).last;
      expect(find.descendant(of: aviso, matching: find.textContaining('10:00 horas: Reflexología')), findsOneWidget);
      expect(find.descendant(of: aviso, matching: find.textContaining('10:35 horas: Facial Básico')), findsOneWidget);
    });
  });
}
