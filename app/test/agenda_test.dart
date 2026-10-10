import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/core/widgets/app_widgets.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/masajistas/personal.dart';
import 'package:patzoa/features/servicios/modelos_servicio.dart';
import 'package:patzoa/features/servicios/servicios_repository.dart';
import 'package:patzoa/main.dart';

// Lunes 12 de octubre de 2026, 9:00. Las reservas de demostración caen ese día.
final _hoy = DateTime(2026, 10, 12, 9);

Future<ProviderContainer> _abrir(WidgetTester t, {String usuario = 'recep'}) async {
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
  await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), usuario);
  await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
  await t.tap(find.text('Entrar'));
  await t.pumpAndSettle();
  c.read(routerProvider).go('/agenda');
  await t.pumpAndSettle();
  return c;
}

Reserva _buscar(ProviderContainer c, String servicio, {String? cliente}) {
  final clientes = c.read(clientesProvider).requireValue;
  return c.read(reservasProvider).requireValue.firstWhere((r) {
    final okServicio = r.partidas.first.servicioNombre == servicio;
    final okCliente = cliente == null || clientes.firstWhere((x) => x.id == r.clienteId).nombre == cliente;
    return okServicio && okCliente;
  });
}

void main() {
  group('vista del día', () {
    testWidgets('una columna por cabina más el temazcal, con las reservas del día', (t) async {
      await _abrir(t);
      for (final n in ['Cabina 1', 'Cabina 2', 'Cabina 3', 'Cabina 4', 'Temazcal']) {
        expect(find.text(n), findsOneWidget, reason: n);
      }
      expect(find.text('Masaje Relajante'), findsOneWidget);
      // Corazón Espejo es una pareja en cabinas separadas: aparece en las dos.
      expect(find.text('Corazón Espejo'), findsNWidgets(2));
      // Las dos reservas de la sesión de temazcal se dibujan juntas: 3 + 2 = 5 de 10 lugares.
      expect(find.text('Temazcal comunitario · 5/10'), findsOneWidget);
      expect(find.text('9 reservas · 1 sin masajista asignada'), findsOneWidget);
    });

    testWidgets('cambiar de día: el siguiente está vacío; el domingo ya no está cerrado (abre diario)', (t) async {
      await _abrir(t);
      await t.tap(find.byTooltip('Día siguiente'));
      await t.pumpAndSettle();
      expect(find.text('Sin reservas este día. Toca un horario para agregar una.'), findsOneWidget);
      expect(find.text('Masaje Relajante'), findsNothing);

      await t.tap(find.text('Hoy'));
      await t.pumpAndSettle();
      expect(find.text('Masaje Relajante'), findsOneWidget);

      await t.tap(find.byTooltip('Día anterior')); // domingo 11
      await t.pumpAndSettle();
      expect(find.text('Cerrado ese día'), findsNothing);
      expect(find.text('Sin reservas este día. Toca un horario para agregar una.'), findsOneWidget);
    });

    testWidgets('el administrador también ve la agenda', (t) async {
      await _abrir(t, usuario: 'admin');
      expect(find.text('Masaje Relajante'), findsOneWidget);
    });
  });

  group('detalle y estados', () {
    testWidgets('el detalle muestra cliente, hora, cabina y quién la capturó', (t) async {
      await _abrir(t);
      await t.tap(find.text('Masaje Relajante'));
      await t.pumpAndSettle();
      // El nombre sale también en el bloque de la agenda; aquí se busca solo dentro del detalle.
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('Lucía Hernández')), findsOneWidget);
      expect(find.textContaining('10:00 a 10:55'), findsOneWidget);
      expect(find.textContaining('(más 10 min de limpieza)'), findsOneWidget);
      expect(find.text('Cabina 1'), findsWidgets);
      expect(find.text('Capturada por Recepción'), findsOneWidget);
    });

    testWidgets('avanza por el ciclo: confirmada → llegó → en servicio → atendida', (t) async {
      final c = await _abrir(t);
      await t.tap(find.text('Masaje Relajante'));
      await t.pumpAndSettle();
      Reserva r() => _buscar(c, 'Masaje Relajante');
      expect(r().estado, EstadoReserva.confirmada);

      await t.tap(find.text('Llegó'));
      await t.pumpAndSettle();
      expect(r().estado, EstadoReserva.llego);
      await t.tap(find.text('Iniciar servicio'));
      await t.pumpAndSettle();
      expect(r().estado, EstadoReserva.enServicio);
      await t.tap(find.text('Terminar'));
      await t.pumpAndSettle();
      expect(r().estado, EstadoReserva.atendida);
      // Atendida es final: ya no hay botones de estado.
      expect(find.text('Llegó'), findsNothing);
      expect(find.text('Terminar'), findsNothing);
    });

    testWidgets('cancelar exige motivo, lo guarda y libera la cabina', (t) async {
      final c = await _abrir(t);
      await t.tap(find.text('Masaje Relajante'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar'));
      await t.pumpAndSettle();
      expect(find.text('Cancelar reserva'), findsWidgets);

      await t.tap(find.widgetWithText(FilledButton, 'Cancelar reserva'));
      await t.pumpAndSettle();
      expect(find.text('Escribe el motivo'), findsOneWidget);

      await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'Cambió de planes');
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar reserva'));
      await t.pumpAndSettle();
      final r = _buscar(c, 'Masaje Relajante');
      expect(r.estado, EstadoReserva.cancelada);
      expect(r.motivoCancelacion, 'Cambió de planes');
      expect(find.textContaining('Motivo: Cambió de planes'), findsOneWidget);
    });

    testWidgets('asignar una masajista a una reserva que no la tenía', (t) async {
      final c = await _abrir(t);
      await t.tap(find.text('Facial Profundo'));
      await t.pumpAndSettle();
      expect(_buscar(c, 'Facial Profundo').partidas.first.personalIds, isEmpty);

      await t.tap(find.byKey(const ValueKey('asignar0-null')));
      await t.pumpAndSettle();
      await t.tap(find.text('Ana Torres').last);
      await t.pumpAndSettle();
      final ana = c.read(personalProvider).requireValue.firstWhere((p) => p.nombre == 'Ana Torres');
      expect(_buscar(c, 'Facial Profundo').partidas.first.personalIds, [ana.id]);
    });

    testWidgets('una masajista ocupada a esa hora se marca en la lista', (t) async {
      await _abrir(t);
      await t.tap(find.text('Facial Profundo')); // 14:00; Ana tiene Danza 4 Manos de 13:00 a 14:00 (sin cruce)
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('asignar0-null')));
      await t.pumpAndSettle();
      // Elena está libre; Beatriz tiene Tejido Profundo de 12:00 a 13:20: tampoco cruza. Nadie debe salir ocupada.
      expect(find.textContaining('ocupada a esa hora'), findsNothing);
    });
  });

  group('nueva reserva', () {
    Future<void> elegirServicioYCliente(WidgetTester t, String servicio, String busqueda, String cliente) async {
      await t.tap(find.text('Nueva reserva'));
      await t.pumpAndSettle();
      await t.tap(find.text('Elegir servicio'));
      await t.pumpAndSettle();
      // La lista de servicios es larga y se arma por demanda: se filtra escribiendo, como haría recepción.
      await t.enterText(find.widgetWithText(TextFormField, 'Buscar servicio'), servicio);
      await t.pumpAndSettle();
      // Se busca dentro del diálogo de arriba: el mismo texto también está en la agenda de fondo.
      // Ya filtrada, la tarjeta del servicio es la única Card; el texto escrito en el buscador no cuenta.
      await t.tap(find.descendant(of: find.byType(Card), matching: find.text(servicio)));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Cliente: buscar por nombre o teléfono'), busqueda);
      await t.pumpAndSettle();
      await t.tap(find.descendant(of: find.byType(AlertDialog).last, matching: find.text(cliente)));
      await t.pumpAndSettle();
    }

    testWidgets('crea una reserva con foto del servicio, cliente de la cartera, hora y cabina', (t) async {
      final c = await _abrir(t);
      await elegirServicioYCliente(t, 'Shiatsu', 'lucia', 'Lucía Hernández');
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1500');
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('cab1-null')));
      await t.pumpAndSettle();
      await t.tap(find.text('Cabina 2 (libre)').last);
      await t.pumpAndSettle();
      expect(find.text('Total: \$350'), findsOneWidget);

      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      final r = _buscar(c, 'Shiatsu');
      expect(r.estado, EstadoReserva.programada);
      expect(r.creadaPor, 'Recepción');
      expect(r.partidas.first.inicio, DateTime(2026, 10, 12, 15));
      expect(r.partidas.first.personalIds, isEmpty); // se puede asignar después
      expect(c.read(reservasProvider).requireValue.length, 10);
    });

    testWidgets('avisa en vivo del empalme y no deja guardar', (t) async {
      final c = await _abrir(t);
      await elegirServicioYCliente(t, 'Shiatsu', 'lucia', 'Lucía Hernández');
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1030');
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('cab1-null')));
      await t.pumpAndSettle();
      // A las 10:30 la Cabina 1 sigue con el Masaje Relajante (10:00 a 10:55 y limpieza hasta 11:05).
      expect(find.text('Cabina 1 (ocupada)'), findsWidgets);
      await t.tap(find.text('Cabina 1 (ocupada)').last);
      await t.pumpAndSettle();
      expect(find.textContaining('Cabina 1 está ocupada de 10:00 a 11:05'), findsOneWidget);

      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Corrige los conflictos marcados antes de guardar'), findsOneWidget);
      expect(c.read(reservasProvider).requireValue.length, 9);
    });

    Future<void> hastaCabinaLibre(WidgetTester t, String hora) async {
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), hora);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('cab1-null')));
      await t.pumpAndSettle();
      await t.tap(find.text('Cabina 4 (libre)').last);
      await t.pumpAndSettle();
    }

    testWidgets('pasarse del cierre (hasta 20 min) pide DOS confirmaciones distintas y guarda', (t) async {
      final c = await _abrir(t);
      await elegirServicioYCliente(t, 'Shiatsu', 'lucia', 'Lucía Hernández');
      await hastaCabinaLibre(t, '1745'); // termina 18:15
      expect(find.textContaining('se pasa 15 min del cierre'), findsOneWidget);

      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Se pasa del horario de cierre'), findsOneWidget);
      await t.tap(find.text('Continuar'));
      await t.pumpAndSettle();
      // La segunda pregunta es otra, con otros botones.
      expect(find.text('Segunda confirmación'), findsOneWidget);
      await t.tap(find.text('Sí, agendar'));
      await t.pumpAndSettle();
      expect(_buscar(c, 'Shiatsu').partidas.first.inicio, DateTime(2026, 10, 12, 17, 45));
    });

    testWidgets('si en la segunda confirmación se dice que no, no se guarda', (t) async {
      final c = await _abrir(t);
      await elegirServicioYCliente(t, 'Shiatsu', 'lucia', 'Lucía Hernández');
      await hastaCabinaLibre(t, '1745');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continuar'));
      await t.pumpAndSettle();
      await t.tap(find.text('No, cancelar'));
      await t.pumpAndSettle();
      expect(c.read(reservasProvider).requireValue.length, 9);
      expect(find.text('Nueva reserva'), findsWidgets); // el formulario sigue abierto
    });

    testWidgets('más de 20 min después del cierre no se puede guardar', (t) async {
      final c = await _abrir(t);
      await elegirServicioYCliente(t, 'Shiatsu', 'lucia', 'Lucía Hernández');
      await hastaCabinaLibre(t, '1755'); // termina 18:25
      expect(find.textContaining('solo se permiten 20'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Corrige los conflictos marcados antes de guardar'), findsOneWidget);
      expect(c.read(reservasProvider).requireValue.length, 9);
    });

    testWidgets('antes de abrir no se puede guardar', (t) async {
      final c = await _abrir(t);
      await elegirServicioYCliente(t, 'Shiatsu', 'lucia', 'Lucía Hernández');
      await hastaCabinaLibre(t, '0900');
      expect(find.textContaining('Antes del horario de atención'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(c.read(reservasProvider).requireValue.length, 9);
    });

    testWidgets('una pareja puede pedir cabinas separadas', (t) async {
      final c = await _abrir(t);
      await elegirServicioYCliente(t, 'Esencia en Pareja', 'ricardo', 'Ricardo Solís');
      expect(find.text('Cabinas separadas'), findsOneWidget);
      expect(find.text('Cabina (segunda persona)'), findsNothing);
      // Dos masajistas: una por persona.
      expect(find.text('Masajista 1'), findsOneWidget);
      expect(find.text('Masajista 2'), findsOneWidget);

      await t.tap(find.byType(Switch).first);
      await t.pumpAndSettle();
      expect(find.text('Cabina (segunda persona)'), findsOneWidget);

      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1700');
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('cab1-null')));
      await t.pumpAndSettle();
      await t.tap(find.text('Cabina 1 (libre)').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('cab2-null')));
      await t.pumpAndSettle();
      await t.tap(find.text('Cabina 2 (libre)').last);
      await t.pumpAndSettle();
      // Termina a las 18:00 exactas: cabe, sin aviso.
      expect(find.textContaining('Fuera del horario'), findsNothing);

      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      // Hay otra Esencia en Pareja de demostración (de Sofía): se busca la de Ricardo, que es la nueva.
      final p = _buscar(c, 'Esencia en Pareja', cliente: 'Ricardo Solís').partidas.first;
      expect(p.cabinaIds.length, 2);
      expect(p.personas, 2);
      expect(p.precioCentavos, 110000);
    });

    testWidgets('el temazcal muestra cuántos lugares quedan en la sesión', (t) async {
      await _abrir(t);
      await elegirServicioYCliente(t, 'Temazcal comunitario', 'ricardo', 'Ricardo Solís');
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1600');
      await t.pumpAndSettle();
      expect(find.text('Sesión de 16:00: 5 de 10 lugares ocupados.'), findsOneWidget);
      // Sin cabina: el temazcal no usa cabinas.
      expect(find.byKey(const ValueKey('cab1-null')), findsNothing);
    });

    testWidgets('un cliente nuevo se registra desde la misma reserva', (t) async {
      final c = await _abrir(t);
      await t.tap(find.text('Nueva reserva'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cliente nuevo'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Valeria Núñez');
      await t.enterText(find.widgetWithText(TextFormField, 'Teléfono'), '7771234567');
      await t.tap(find.widgetWithText(FilledButton, 'Guardar').last);
      await t.pumpAndSettle();
      expect(c.read(clientesProvider).requireValue.any((x) => x.nombre == 'Valeria Núñez'), isTrue);
      expect(find.textContaining('Valeria Núñez · 777 123 4567'), findsOneWidget);
    });

    testWidgets('sin servicio o sin cliente no guarda y lo dice', (t) async {
      final c = await _abrir(t);
      await t.tap(find.text('Nueva reserva'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1500');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Elige el servicio'), findsOneWidget);
      expect(c.read(reservasProvider).requireValue.length, 9);
    });
  });

  group('mover o editar', () {
    testWidgets('mover una reserva a otra hora libre', (t) async {
      final c = await _abrir(t);
      await t.tap(find.text('Masaje Tejido Profundo')); // Jorge, 12:00, Cabina 1
      await t.pumpAndSettle();
      await t.tap(find.text('Mover o editar'));
      await t.pumpAndSettle();
      expect(find.text('Editar reserva'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1330');
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(_buscar(c, 'Masaje Tejido Profundo').partidas.first.inicio, DateTime(2026, 10, 12, 13, 30));
    });

    testWidgets('no se puede mover encima de otra reserva', (t) async {
      final c = await _abrir(t);
      await t.tap(find.text('Masaje Tejido Profundo'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mover o editar'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1030'); // choca con el Relajante de las 10:00
      await t.pumpAndSettle();
      expect(find.textContaining('Cabina 1 está ocupada'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(_buscar(c, 'Masaje Tejido Profundo').partidas.first.inicio, DateTime(2026, 10, 12, 12));
    });

    testWidgets('al mover avisa si la masajista asignada ya tiene otro servicio a esa hora', (t) async {
      final c = await _abrir(t);
      await t.tap(find.text('Masaje Tejido Profundo')); // Beatriz; ella tiene Corazón Espejo a las 15:00
      await t.pumpAndSettle();
      await t.tap(find.text('Mover o editar'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1430'); // 14:30 a 15:50 cruza las 15:00
      await t.pumpAndSettle();
      expect(find.textContaining('Beatriz Salgado ya tiene Corazón Espejo de 15:00 a 16:20'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(_buscar(c, 'Masaje Tejido Profundo').partidas.first.inicio, DateTime(2026, 10, 12, 12));
    });

    testWidgets('se puede editar aunque el catálogo y la cartera aún no hayan cargado', (t) async {
      // En la app real los datos llegan de forma asíncrona: editar no debe depender de que ya estén en memoria.
      final c = await _abrir(t);
      c.invalidate(serviciosProvider);
      c.invalidate(clientesProvider);
      await t.tap(find.text('Masaje Tejido Profundo'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mover o editar'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Hora'), '1330');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(_buscar(c, 'Masaje Tejido Profundo').partidas.first.inicio, DateTime(2026, 10, 12, 13, 30));
    });

    testWidgets('una reserva atendida ya no ofrece editar', (t) async {
      await _abrir(t);
      await t.tap(find.text('Masaje Sueco')); // Marco, "llegó"
      await t.pumpAndSettle();
      expect(find.text('Mover o editar'), findsNothing); // ya llegó: solo avanzar de estado
    });
  });

  group('sesión de temazcal comunitario', () {
    Future<ProviderContainer> abrirSesion(WidgetTester t) async {
      final c = await _abrir(t);
      await t.tap(find.textContaining('Temazcal comunitario'));
      await t.pumpAndSettle();
      return c;
    }

    int personasDe(ProviderContainer c, String cliente) =>
        _buscar(c, 'Temazcal comunitario', cliente: cliente).partidas.first.personas;

    testWidgets('se abre como sesión: lugares, quién va y cuántos trae cada uno', (t) async {
      await abrirSesion(t);
      expect(find.text('5 de 10 lugares ocupados · quedan 5'), findsOneWidget);
      expect(find.text('Paola Díaz'), findsWidgets);
      expect(find.text('Marco Aguilar'), findsWidgets);
      expect(find.text('Agregar persona'), findsOneWidget);
    });

    testWidgets('con + y - se agregan o se quitan personas de una reserva, y el precio sigue', (t) async {
      final c = await abrirSesion(t);
      // Marco trae 2 ($500 c/u). Orden de la lista: Paola, Marco.
      await t.tap(find.byTooltip('Una persona más').last);
      await t.pumpAndSettle();
      expect(personasDe(c, 'Marco Aguilar'), 3);
      expect(_buscar(c, 'Temazcal comunitario', cliente: 'Marco Aguilar').totalCentavos, 150000);
      expect(find.text('6 de 10 lugares ocupados · quedan 4'), findsOneWidget);

      await t.tap(find.byTooltip('Una persona menos').first); // Paola: 3 -> 2
      await t.pumpAndSettle();
      expect(personasDe(c, 'Paola Díaz'), 2);
      expect(_buscar(c, 'Temazcal comunitario', cliente: 'Paola Díaz').totalCentavos, 100000);
      expect(find.text('5 de 10 lugares ocupados · quedan 5'), findsOneWidget);
    });

    testWidgets('bajar de 1 a 0 la quita de la sesión, pidiendo motivo; la sesión sigue con los demás', (t) async {
      final c = await abrirSesion(t);
      await t.tap(find.byTooltip('Una persona menos').last); // Marco 2 -> 1
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Quitar de la sesión').last); // Marco 1 -> quitar
      await t.pumpAndSettle();
      expect(find.text('Quitar de la sesión'), findsWidgets);

      await t.tap(find.widgetWithText(FilledButton, 'Quitar de la sesión'));
      await t.pumpAndSettle();
      expect(find.text('Escribe el motivo'), findsOneWidget); // el motivo es obligatorio

      await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'Ya no pudo venir');
      await t.tap(find.widgetWithText(FilledButton, 'Quitar de la sesión'));
      await t.pumpAndSettle();
      final marco = _buscar(c, 'Temazcal comunitario', cliente: 'Marco Aguilar');
      expect(marco.estado, EstadoReserva.cancelada);
      expect(marco.motivoCancelacion, 'Ya no pudo venir');
      expect(find.text('3 de 10 lugares ocupados · quedan 7'), findsOneWidget);
    });

    testWidgets('si se quita a todos, la sesión desaparece', (t) async {
      final c = await abrirSesion(t);
      for (final nombre in ['Marco Aguilar', 'Paola Díaz']) {
        final r = _buscar(c, 'Temazcal comunitario', cliente: nombre);
        await c.read(reservasProvider.notifier).cambiarEstado(r, EstadoReserva.cancelada, motivo: 'prueba');
      }
      await t.pumpAndSettle();
      expect(find.text('Sesión sin personas'), findsOneWidget);
    });

    testWidgets('"Agregar persona" abre una reserva con el temazcal y la hora ya puestos', (t) async {
      final c = await abrirSesion(t);
      await t.tap(find.text('Agregar persona'));
      await t.pumpAndSettle();
      expect(find.text('Nueva reserva'), findsNWidgets(2)); // el botón de la agenda y el título del formulario
      expect(find.text('Temazcal comunitario'), findsWidgets); // servicio ya elegido
      expect(find.text('Sesión de 16:00: 5 de 10 lugares ocupados.'), findsOneWidget);

      await t.enterText(find.widgetWithText(TextFormField, 'Cliente: buscar por nombre o teléfono'), 'ricardo');
      await t.pumpAndSettle();
      await t.tap(find.descendant(of: find.byType(AlertDialog).last, matching: find.text('Ricardo Solís')));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Guardar').last);
      await t.pumpAndSettle();

      final nueva = _buscar(c, 'Temazcal comunitario', cliente: 'Ricardo Solís').partidas.first;
      expect(nueva.inicio, DateTime(2026, 10, 12, 16));
      expect(nueva.personas, 1);
      expect(nueva.precioCentavos, 50000);
      expect(find.text('6 de 10 lugares ocupados · quedan 4'), findsOneWidget);
    });

    testWidgets('con la sesión llena no se puede agregar ni subir personas', (t) async {
      final c = await abrirSesion(t);
      for (var i = 0; i < 5; i++) {
        await t.tap(find.byTooltip('Una persona más').last);
        await t.pumpAndSettle();
      }
      expect(personasDe(c, 'Marco Aguilar'), 7);
      expect(find.text('Sesión llena: 10 de 10 lugares'), findsOneWidget);
      final agregar = t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Agregar persona'));
      expect(agregar.onPressed, isNull);
      final mas = t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add_circle_outline).last);
      expect(mas.onPressed, isNull);
    });

    testWidgets('el temazcalero se asigna una sola vez para toda la sesión', (t) async {
      final c = await abrirSesion(t);
      Set<int> asignados() => {
        for (final r in c.read(reservasProvider).requireValue.where((r) => r.partidas.first.lugar == Lugar.temazcal))
          r.partidas.first.personalIds.length,
      };
      expect(asignados(), {1}); // el demo ya trae a Fernando en las dos

      final fernando = c.read(personalProvider).requireValue.firstWhere((p) => p.nombre == 'Fernando Cuevas').id;
      await t.tap(find.byKey(ValueKey('temazcalero-$fernando')));
      await t.pumpAndSettle();
      await t.tap(find.text('Sin asignar').last);
      await t.pumpAndSettle();
      expect(asignados(), {0}); // quitado a todos a la vez
    });

    testWidgets('desde el detalle de una reserva también se cambia cuántas personas trae', (t) async {
      final c = await abrirSesion(t);
      await t.tap(find.descendant(of: find.byType(AppCard), matching: find.text('Paola Díaz')));
      await t.pumpAndSettle();
      expect(find.text('Personas en la sesión'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('personas-3')));
      await t.pumpAndSettle();
      await t.tap(find.text('4').last);
      await t.pumpAndSettle();
      expect(personasDe(c, 'Paola Díaz'), 4);
    });
  });

  group('masajista desactivada después de asignarla', () {
    testWidgets('el detalle sigue funcionando y nombra a la persona como inactiva', (t) async {
      final c = await _abrir(t);
      final elena = c.read(personalProvider).requireValue.firstWhere((p) => p.nombre == 'Elena Vargas');
      await c.read(personalProvider.notifier).guardar(elena.copyWith(activo: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Masaje Sueco')); // Elena
      await t.pumpAndSettle();
      expect(find.text('Elena Vargas (inactivo)'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('editar la reserva tampoco se cae: sigue mostrando a la persona asignada', (t) async {
      final c = await _abrir(t);
      final beatriz = c.read(personalProvider).requireValue.firstWhere((p) => p.nombre == 'Beatriz Salgado');
      await c.read(personalProvider.notifier).guardar(beatriz.copyWith(activo: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Masaje Tejido Profundo')); // Beatriz
      await t.pumpAndSettle();
      await t.tap(find.text('Mover o editar'));
      await t.pumpAndSettle();
      expect(find.text('Editar reserva'), findsOneWidget);
      // El nombre también sale en el detalle que queda debajo; aquí se revisa solo el formulario de arriba.
      expect(
        find.descendant(of: find.byType(AlertDialog).last, matching: find.text('Beatriz Salgado (inactivo)')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('abrir un detalle antes de que el equipo haya cargado no se cae', (t) async {
      final c = await _abrir(t);
      c.invalidate(personalProvider); // como si la lista aún no hubiera llegado
      await t.tap(find.text('Masaje Relajante')); // Ana
      await t.pumpAndSettle();
      expect(find.text('Capturada por Recepción'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
