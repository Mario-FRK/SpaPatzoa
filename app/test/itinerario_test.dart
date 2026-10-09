
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/cabinas/cabinas.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/masajistas/itinerario.dart';
import 'package:patzoa/features/masajistas/personal.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';
import 'package:patzoa/main.dart';

// Lunes 12 de octubre de 2026, 9:00. Las reservas de demostración caen ese día.
final _hoy = DateTime(2026, 10, 12, 9);
final _lunes = DateTime(2026, 10, 12);
final _martes = DateTime(2026, 10, 13);
final _proximoLunes = DateTime(2026, 10, 19);

final _cabinas = cabinasIniciales();
final _personal = personalInicial();
final _clientes = clientesDemo(_hoy);
final _reservas = reservasDemo(
  hoy: _hoy,
  servicios: serviciosIniciales(),
  cabinas: _cabinas,
  personal: _personal,
  clientes: _clientes,
);

String _idPersonal(String nombre) => _personal.firstWhere((p) => p.nombre == nombre).id;

List<FilaItinerario> _de(String nombre, {DateTime? desde, DateTime? hasta, List<Reserva>? reservas}) => construirItinerario(
  personalId: _idPersonal(nombre),
  reservas: reservas ?? _reservas,
  nombresClientes: {for (final c in _clientes) c.id: c.nombre},
  nombresCabinas: {for (final c in _cabinas) c.id: c.nombre},
  nombresPersonal: {for (final p in _personal) p.id: p.nombre},
  desde: desde ?? _lunes,
  hasta: hasta ?? _martes,
);

/// Texto legible de un PDF sin comprimir (el PDF escribe una palabra por bloque).
String _textoDelPdf(Uint8List pdf) =>
    RegExp(r'\[\((.*?)\)\]TJ').allMatches(String.fromCharCodes(pdf)).map((m) => m.group(1)!).join(' ');

const _prohibidas = ['\$', 'anticipo', 'saldo', 'precio', 'pagado', 'cobro', '777 000'];

void main() {
  group('qué le toca a cada persona', () {
    test('Ana: dos servicios del día, en orden de hora, con su cabina y su cliente', () {
      final f = _de('Ana Torres');
      expect(f.map((x) => x.servicio), ['Masaje Relajante', 'Danza 4 Manos']);
      expect(f[0].horas, '10:00–10:55');
      expect(f[0].clientes, 'Lucía Hernández');
      expect(f[0].lugar, 'Cabina 1');
      expect(f[0].con, isEmpty);
      expect(f[1].horas, '13:00–14:00');
      expect(f[1].lugar, 'Cabina 4');
      expect(f[1].con, 'Carmen Ruiz'); // Danza 4 Manos la dan dos
    });

    test('una pareja aparece a las dos masajistas, cada una "con" la otra', () {
      final carmen = _de('Carmen Ruiz').firstWhere((x) => x.servicio == 'Esencia en Pareja');
      final daniela = _de('Daniela Ortega').single;
      expect(carmen.con, 'Daniela Ortega');
      expect(daniela.con, 'Carmen Ruiz');
      expect(carmen.personas, 2);
      expect(daniela.servicio, 'Esencia en Pareja');
    });

    test('una pareja en cabinas separadas dice las dos cabinas', () {
      final elena = _de('Elena Vargas').firstWhere((x) => x.servicio == 'Corazón Espejo');
      expect(elena.lugar, 'Cabina 3 y Cabina 4');
      expect(elena.con, 'Beatriz Salgado');
    });

    test('el temazcalero ve la sesión como UN renglón con todos sus clientes', () {
      final f = _de('Fernando Cuevas');
      expect(f.length, 1);
      expect(f.single.esSesion, isTrue);
      expect(f.single.personas, 5);
      expect(f.single.reservas, 2);
      expect(f.single.clientes, 'Paola Díaz, Marco Aguilar');
      expect(f.single.lugar, 'Temazcal');
    });

    test('quien no tiene nada asignado ese día no tiene renglones', () {
      expect(_de('Ana Torres', desde: _martes, hasta: DateTime(2026, 10, 14)), isEmpty);
      // Paola tiene un facial sin masajista: no está en el itinerario de nadie.
      final todos = [for (final p in _personal) ..._de(p.nombre)];
      expect(todos.where((x) => x.servicio == 'Facial Profundo'), isEmpty);
    });

    test('el rango incluye el inicio y excluye el final', () {
      // Relajante empieza a las 10:00 del lunes.
      expect(_de('Ana Torres', desde: _lunes, hasta: DateTime(2026, 10, 12, 10)).isEmpty, isTrue);
      expect(_de('Ana Torres', desde: DateTime(2026, 10, 12, 10), hasta: DateTime(2026, 10, 12, 10, 1)).length, 1);
    });

    test('la semana trae lo de toda la semana y no la siguiente', () {
      expect(_de('Ana Torres', desde: _lunes, hasta: _proximoLunes).length, 2);
      expect(_de('Ana Torres', desde: _proximoLunes, hasta: DateTime(2026, 10, 26)), isEmpty);
    });

    test('las reservas canceladas o sin asistencia no cuentan', () {
      final relajante = _reservas.firstWhere((r) => r.partidas.first.servicioNombre == 'Masaje Relajante');
      final canceladas = [
        for (final r in _reservas)
          if (r.id == relajante.id) r.conEstado(EstadoReserva.cancelada, motivo: 'x') else r,
      ];
      expect(_de('Ana Torres', reservas: canceladas).map((x) => x.servicio), ['Danza 4 Manos']);
      final sinAsistir = [
        for (final r in _reservas)
          if (r.id == relajante.id) r.conEstado(EstadoReserva.noAsistio) else r,
      ];
      expect(_de('Ana Torres', reservas: sinAsistir).map((x) => x.servicio), ['Danza 4 Manos']);
    });

    test('se agrupa por día para dibujar un encabezado por día', () {
      final semana = _de('Ana Torres', desde: _lunes, hasta: _proximoLunes);
      expect(porDia(semana).keys.toList(), [_lunes]);
    });
  });

  group('texto para pasar por WhatsApp', () {
    test('un día: encabezado, renglones con hora, servicio, cliente y lugar', () {
      final t = itinerarioTexto('Ana Torres', _de('Ana Torres'), _lunes, _martes);
      expect(t, startsWith('Itinerario de Ana Torres\nLunes 12 de octubre de 2026\n'));
      expect(t, contains('10:00–10:55  Masaje Relajante · Lucía Hernández · Cabina 1'));
      expect(t, contains('13:00–14:00  Danza 4 Manos · Ricardo Solís · Cabina 4 (con Carmen Ruiz)'));
    });

    test('la sesión de temazcal dice cuántas personas y quiénes', () {
      final t = itinerarioTexto('Fernando Cuevas', _de('Fernando Cuevas'), _lunes, _martes);
      expect(t, contains('5 personas: Paola Díaz, Marco Aguilar'));
    });

    test('la semana lleva el nombre de cada día', () {
      final t = itinerarioTexto('Ana Torres', _de('Ana Torres', desde: _lunes, hasta: _proximoLunes), _lunes, _proximoLunes);
      expect(t, contains('12 – 18 oct 2026'));
      expect(t, contains('Lunes 12 de octubre de 2026\n10:00'));
    });

    test('sin servicios lo dice', () {
      final t = itinerarioTexto('Ana Torres', const [], _martes, DateTime(2026, 10, 14));
      expect(t, contains('Sin servicios asignados.'));
    });

    test('es interno pero nunca lleva teléfonos, precios ni pagos', () {
      final t = itinerarioTexto('Ana Torres', _de('Ana Torres'), _lunes, _martes).toLowerCase();
      for (final palabra in _prohibidas) {
        expect(t.contains(palabra), isFalse, reason: palabra);
      }
    });
  });

  group('PDF', () {
    test('es un PDF válido con la persona, el tramo y sus renglones', () async {
      final pdf = await generarItinerarioPdf('Ana Torres', _de('Ana Torres'), _lunes, _martes, comprimir: false);
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      final t = _textoDelPdf(pdf);
      expect(t, contains('Ana Torres'));
      expect(t, contains('Lunes 12 de octubre de 2026'));
      expect(t, contains('10:00–10:55'.replaceAll('–', '-')));
      expect(t, contains('Masaje Relajante'));
      expect(t, contains('Lucía Hernández'));
      expect(t, contains('Cabina 4'));
      expect(t, contains('con Carmen Ruiz'));
      expect(t, contains('Uso interno'));
    });

    test('la semana lleva un encabezado por día', () async {
      final pdf = await generarItinerarioPdf('Ana Torres', _de('Ana Torres', desde: _lunes, hasta: _proximoLunes), _lunes, _proximoLunes, comprimir: false);
      final t = _textoDelPdf(pdf);
      expect(t, contains('12 - 18 oct 2026'));
      expect(t, contains('Lunes 12 de octubre de 2026'));
    });

    test('sin servicios el PDF dice que no hay', () async {
      final pdf = await generarItinerarioPdf('Ana Torres', const [], _martes, DateTime(2026, 10, 14), comprimir: false);
      expect(_textoDelPdf(pdf), contains('Sin servicios asignados.'));
    });

    test('nunca lleva teléfonos, precios ni pagos', () async {
      final pdf = await generarItinerarioPdf('Fernando Cuevas', _de('Fernando Cuevas'), _lunes, _martes, comprimir: false);
      final t = _textoDelPdf(pdf).toLowerCase();
      expect(t, isNotEmpty);
      for (final palabra in _prohibidas) {
        expect(t.contains(palabra), isFalse, reason: palabra);
      }
    });

    test('muchas filas siguen siendo un PDF válido (varias páginas)', () async {
      final r = _reservas.first;
      final muchas = [
        for (var i = 0; i < 80; i++)
          FilaItinerario(
            inicio: DateTime(2026, 10, 12, 10).add(Duration(minutes: i)),
            fin: DateTime(2026, 10, 12, 11).add(Duration(minutes: i)),
            servicio: 'Servicio $i',
            clientes: 'Cliente $i',
            lugar: 'Cabina 1',
            personas: 1,
            estado: r.estado,
          ),
      ];
      final pdf = await generarItinerarioPdf('Ana Torres', muchas, _lunes, _martes, comprimir: false);
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      expect(_textoDelPdf(pdf), contains('Servicio 79'));
    });
  });

  group('pantalla', () {
    Future<ProviderContainer> abrir(WidgetTester t, {String usuario = 'recep'}) async {
      t.view.physicalSize = const Size(1500, 1300);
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
      c.read(routerProvider).go('/masajistas');
      await t.pumpAndSettle();
      // Las reservas se cargan al abrir la agenda; aquí se piden a mano porque no se visita.
      await c.read(reservasProvider.future);
      return c;
    }

    testWidgets('cada persona tiene su botón de itinerario, y lo ven los dos roles', (t) async {
      await abrir(t);
      expect(find.byTooltip('Ver itinerario'), findsNWidgets(6));
    });

    testWidgets('el administrador también lo ve', (t) async {
      await abrir(t, usuario: 'admin');
      expect(find.byTooltip('Ver itinerario'), findsNWidgets(6));
    });

    testWidgets('abre el itinerario de Ana con su tabla del día', (t) async {
      await abrir(t);
      await t.tap(find.byTooltip('Ver itinerario').first); // Ana Torres es la primera
      await t.pumpAndSettle();
      expect(find.text('Itinerario · Ana Torres'), findsOneWidget);
      expect(find.text('Lunes 12 de octubre de 2026'), findsOneWidget);
      for (final x in ['Hora', 'Servicio', 'Cliente', 'Lugar', 'Pers.']) {
        expect(find.text(x), findsOneWidget, reason: x);
      }
      expect(find.text('10:00–10:55'), findsOneWidget);
      expect(find.text('Masaje Relajante'), findsOneWidget);
      expect(find.text('Lucía Hernández'), findsOneWidget);
      expect(find.text('Danza 4 Manos'), findsOneWidget);
      expect(find.text('con Carmen Ruiz'), findsOneWidget);
      expect(find.text('Uso interno: lleva servicio, cliente y lugar; nunca teléfonos ni pagos.'), findsOneWidget);
    });

    testWidgets('cambiar de día y de semana', (t) async {
      await abrir(t);
      await t.tap(find.byTooltip('Ver itinerario').first);
      await t.pumpAndSettle();

      await t.tap(find.byTooltip('Día siguiente'));
      await t.pumpAndSettle();
      expect(find.text('Martes 13 de octubre de 2026'), findsOneWidget);
      expect(find.text('Sin servicios asignados este día.'), findsOneWidget);

      await t.tap(find.text('Hoy'));
      await t.pumpAndSettle();
      expect(find.text('Masaje Relajante'), findsOneWidget);

      await t.tap(find.text('Semana'));
      await t.pumpAndSettle();
      expect(find.text('12 – 18 oct 2026'), findsOneWidget);
      expect(find.text('Masaje Relajante'), findsOneWidget);
      await t.tap(find.byTooltip('Semana siguiente'));
      await t.pumpAndSettle();
      expect(find.text('Sin servicios asignados esta semana.'), findsOneWidget);
    });

    testWidgets('el temazcalero ve la sesión con sus personas', (t) async {
      await abrir(t);
      await t.tap(find.byTooltip('Ver itinerario').last); // Fernando Cuevas es el último
      await t.pumpAndSettle();
      expect(find.text('Itinerario · Fernando Cuevas'), findsOneWidget);
      expect(find.text('Temazcal comunitario'), findsOneWidget);
      expect(find.text('Paola Díaz, Marco Aguilar (2 reservas)'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
    });

    testWidgets('copia el itinerario como texto', (t) async {
      await abrir(t);
      String? copiado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copiado = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await t.tap(find.byTooltip('Ver itinerario').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Copiar texto'));
      await t.pumpAndSettle();
      expect(copiado, startsWith('Itinerario de Ana Torres'));
      expect(copiado, contains('Masaje Relajante · Lucía Hernández · Cabina 1'));
      expect(find.text('Itinerario copiado'), findsOneWidget);
      expect(find.text('Descargar PDF'), findsOneWidget);
    });
  });
}
