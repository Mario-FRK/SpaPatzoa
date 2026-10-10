import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/agenda/motor_reservas.dart';
import 'package:patzoa/features/servicios/modelos_servicio.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';

// Lunes 12 de octubre de 2026: día laborable fijo, para que las pruebas no dependan de cuándo se corran.
final _lunes = DateTime(2026, 10, 12);
DateTime _a(int h, [int m = 0]) => DateTime(2026, 10, 12, h, m);

final _catalogo = serviciosIniciales();
Servicio _s(String nombre) => _catalogo.firstWhere((s) => s.nombre == nombre);

int _n = 0;
Partida _p(
  String servicio,
  DateTime inicio, {
  List<String> cabinas = const ['c1'],
  List<String> personal = const [],
  int personas = 1,
  int? zonas,
}) => Partida.deServicio(
  _s(servicio),
  id: 'p${_n++}',
  inicio: inicio,
  cabinaIds: cabinas,
  personalIds: personal,
  personas: personas,
  zonas: zonas,
);

Set<TipoConflicto> _tipos(Partida nueva, Iterable<Partida> existentes) =>
    validarPartida(nueva, existentes).map((c) => c.tipo).toSet();

void main() {
  test('el 12 de octubre de 2026 es lunes (las demás pruebas dependen de esto)', () {
    expect(_lunes.weekday, DateTime.monday);
  });

  group('cabinas y limpieza', () {
    // Shiatsu: 30 min + 10 de limpieza => la cabina está ocupada de 10:00 a 10:40.
    final existente = _p('Shiatsu', _a(10));

    test('una cabina libre no tiene conflictos', () {
      expect(validarPartida(_p('Shiatsu', _a(11)), [existente]), isEmpty);
    });

    test('empalme directo en la misma cabina', () {
      expect(_tipos(_p('Shiatsu', _a(10, 15)), [existente]), {TipoConflicto.cabinaOcupada});
    });

    test('la limpieza cuenta: a las 10:30 la cabina aún no está lista, a las 10:40 sí', () {
      expect(_tipos(_p('Shiatsu', _a(10, 30)), [existente]), {TipoConflicto.cabinaOcupada});
      expect(validarPartida(_p('Shiatsu', _a(10, 40)), [existente]), isEmpty);
    });

    test('la limpieza de la reserva NUEVA también cuenta contra la que viene después', () {
      final despues = _p('Shiatsu', _a(11));
      // 10:30 + 30 min = 11:00, pero con su limpieza llega a 11:10 y choca con la de las 11:00.
      expect(_tipos(_p('Shiatsu', _a(10, 30)), [despues]), {TipoConflicto.cabinaOcupada});
      // 10:20 + 30 = 10:50 + 10 de limpieza = 11:00: queda justo, sin empalme.
      expect(validarPartida(_p('Shiatsu', _a(10, 20)), [despues]), isEmpty);
    });

    test('otra cabina sí está libre a la misma hora', () {
      expect(validarPartida(_p('Shiatsu', _a(10), cabinas: ['c2']), [existente]), isEmpty);
    });

    test('al editar una partida no choca consigo misma', () {
      final movida = existente.copyWith(inicio: _a(10, 10));
      expect(validarPartida(movida, [existente]), isEmpty);
    });

    test('sin cabina elegida es un conflicto duro', () {
      final c = validarPartida(_p('Shiatsu', _a(11), cabinas: const []), const []);
      expect(c.map((x) => x.tipo), contains(TipoConflicto.sinCabina));
      expect(c.every((x) => x.esDuro), isTrue);
    });

    test('el mensaje nombra la cabina y la hora, no un id', () {
      final c = validarPartida(
        _p('Shiatsu', _a(10, 15)),
        [existente],
        nombreCabina: (id) => 'Cabina ${id.substring(1)}',
      );
      expect(c.single.mensaje, contains('Cabina 1'));
      expect(c.single.mensaje, contains('10:40'));
    });
  });

  group('parejas en cabinas separadas', () {
    test('si una de las dos cabinas está ocupada, hay conflicto', () {
      final ocupada = _p('Shiatsu', _a(10), cabinas: ['c2']);
      final pareja = _p('Esencia en Pareja', _a(10), cabinas: ['c1', 'c2'], personas: 2);
      expect(_tipos(pareja, [ocupada]), {TipoConflicto.cabinaOcupada});
    });

    test('en una sola cabina doble, mientras esté libre, no hay conflicto', () {
      expect(validarPartida(_p('Esencia en Pareja', _a(10), personas: 2), const []), isEmpty);
    });
  });

  group('masajistas', () {
    final conAna = _p('Masaje Relajante', _a(10), personal: ['ana']); // 55 min: 10:00 a 10:55

    test('una masajista no puede tener dos servicios a la vez, aunque sean en cabinas distintas', () {
      final otra = _p('Shiatsu', _a(10, 30), cabinas: ['c2'], personal: ['ana']);
      expect(_tipos(otra, [conAna]), {TipoConflicto.masajistaOcupada});
    });

    test('la limpieza de la cabina NO le cuenta a la masajista', () {
      // Termina a las 10:55; la cabina sigue ocupada hasta 11:05, pero ella puede empezar otro a las 10:55.
      final otra = _p('Shiatsu', _a(10, 55), cabinas: ['c2'], personal: ['ana']);
      expect(validarPartida(otra, [conAna]), isEmpty);
    });

    test('otra masajista sí puede a la misma hora', () {
      final otra = _p('Shiatsu', _a(10, 30), cabinas: ['c2'], personal: ['beatriz']);
      expect(validarPartida(otra, [conAna]), isEmpty);
    });

    test('sin masajista asignada la reserva se acepta (se asigna después)', () {
      expect(validarPartida(_p('Shiatsu', _a(14)), const []), isEmpty);
    });

    test('no se pueden asignar más masajistas de las que lleva el servicio', () {
      expect(_tipos(_p('Shiatsu', _a(14), personal: ['ana', 'beatriz']), const []), {TipoConflicto.masajistasDeMas});
      expect(validarPartida(_p('Danza 4 Manos', _a(14), personal: ['ana', 'beatriz']), const []), isEmpty);
    });

    test('las parejas admiten hasta 2 masajistas (una por persona)', () {
      expect(_s('Corazón Espejo').terapeutas, 2);
      expect(validarPartida(_p('Corazón Espejo', _a(14), personal: ['ana', 'beatriz'], personas: 2), const []), isEmpty);
    });
  });

  group('temazcal', () {
    // Comunitario: 80 min + 10 de limpieza => ocupado de 16:00 a 17:30. Cupo 10.
    Partida comunitario(DateTime inicio, int personas) =>
        _p('Temazcal comunitario', inicio, cabinas: const [], personas: personas);

    test('reservas que empiezan a la misma hora entran juntas hasta llenar el cupo', () {
      final grupo = [comunitario(_a(16), 4), comunitario(_a(16), 5)]; // 9 de 10
      expect(validarPartida(comunitario(_a(16), 1), grupo), isEmpty); // 10 de 10
    });

    test('al pasar del cupo avisa cuántos lugares quedan', () {
      final grupo = [comunitario(_a(16), 4), comunitario(_a(16), 5)];
      final c = validarPartida(comunitario(_a(16), 2), grupo);
      expect(c.map((x) => x.tipo), [TipoConflicto.cupoTemazcal]);
      expect(c.single.mensaje, contains('Solo quedan 1 lugar'));
    });

    test('una sesión llena lo dice', () {
      final c = validarPartida(comunitario(_a(16), 1), [comunitario(_a(16), 10)]);
      expect(c.single.mensaje, contains('ya está llena'));
    });

    test('otra sesión a distinta hora que se traslapa NO se junta: el temazcal está ocupado', () {
      expect(_tipos(comunitario(_a(16, 30), 2), [comunitario(_a(16), 4)]), {TipoConflicto.temazcalOcupado});
    });

    test('con la limpieza terminada se puede abrir otra sesión', () {
      // 10:00 + 80 min = 11:20, más 10 de limpieza = 11:30.
      expect(_tipos(comunitario(_a(11, 20), 2), [comunitario(_a(10), 4)]), {TipoConflicto.temazcalOcupado});
      expect(validarPartida(comunitario(_a(11, 30), 2), [comunitario(_a(10), 4)]), isEmpty);
    });

    test('el privado bloquea todo el temazcal, y al revés', () {
      final privado = _p('Temazcal privado', _a(16), cabinas: const [], personas: 2);
      expect(_tipos(comunitario(_a(16), 3), [privado]), {TipoConflicto.temazcalOcupado});
      expect(_tipos(privado, [comunitario(_a(16), 3)]), {TipoConflicto.temazcalOcupado});
    });

    test('el privado admite máximo 3 personas', () {
      final cuatro = _p('Temazcal privado', _a(16), cabinas: const [], personas: 4);
      expect(_tipos(cuatro, const []), {TipoConflicto.cupoTemazcal});
    });

    test('el mismo temazcalero dirige a todos los de la misma sesión, pero no a dos sesiones distintas', () {
      final a = _p('Temazcal comunitario', _a(10), cabinas: const [], personas: 3, personal: ['fer']);
      final misma = _p('Temazcal comunitario', _a(10), cabinas: const [], personas: 2, personal: ['fer']);
      expect(validarPartida(misma, [a]), isEmpty);
      // A las 10:30 el temazcal está ocupado y, además, el temazcalero tampoco puede estar en dos sesiones.
      final otra = _p('Temazcal comunitario', _a(10, 30), cabinas: const [], personas: 2, personal: ['fer']);
      expect(_tipos(otra, [a]), {TipoConflicto.temazcalOcupado, TipoConflicto.masajistaOcupada});
    });

    test('el temazcal no usa cabinas: no pide cabina ni choca con ellas', () {
      final cabinaOcupada = _p('Shiatsu', _a(16));
      expect(validarPartida(comunitario(_a(16), 2), [cabinaOcupada]), isEmpty);
    });
  });

  group('horario y tolerancia de cierre', () {
    test('dentro de horario no hay avisos', () {
      expect(validarPartida(_p('Shiatsu', _a(10)), const []), isEmpty);
      // Termina justo a las 18:00: cabe. La limpieza puede pasarse del cierre.
      expect(validarPartida(_p('Shiatsu', _a(17, 30)), const []), isEmpty);
    });

    test('terminar hasta 20 min después del cierre se permite, con doble confirmación', () {
      // Shiatsu dura 30 min: empezar 17:45 termina 18:15; empezar 17:50 termina 18:20 (el límite).
      for (final inicio in [_a(17, 45), _a(17, 50)]) {
        final c = validarPartida(_p('Shiatsu', inicio), const []);
        expect(c.map((x) => x.tipo), [TipoConflicto.pasaDelCierre], reason: '$inicio');
        expect(c.single.requiereDobleConfirmacion, isTrue);
        expect(c.single.esDuro, isFalse); // no bloquea: pide confirmar dos veces
      }
    });

    test('el mensaje dice a qué hora terminaría y cuántos minutos se pasa', () {
      final c = validarPartida(_p('Shiatsu', _a(17, 45)), const []);
      expect(c.single.mensaje, contains('18:15'));
      expect(c.single.mensaje, contains('15 min'));
    });

    test('más de 20 min después del cierre ya no se agenda', () {
      final c = validarPartida(_p('Shiatsu', _a(17, 55)), const []); // termina 18:25
      expect(c.map((x) => x.tipo), [TipoConflicto.fueraDeHorario]);
      expect(c.single.esDuro, isTrue);
      expect(c.single.mensaje, contains('25 min'));
    });

    test('antes de abrir no hay tolerancia', () {
      final c = validarPartida(_p('Shiatsu', _a(9, 40)), const []);
      expect(c.map((x) => x.tipo), [TipoConflicto.fueraDeHorario]);
      expect(c.single.esDuro, isTrue);
    });

    test('un servicio que cruza la medianoche o termina otro día es fuera de horario', () {
      final c = validarPartida(_p('Eterna Armonía', DateTime(2026, 10, 12, 23)), const []);
      expect(c.map((x) => x.tipo), contains(TipoConflicto.fueraDeHorario));
      expect(c.any((x) => x.esDuro), isTrue);
    });

    test('abre todos los días: el domingo sí se agenda', () {
      final domingo = _p('Shiatsu', DateTime(2026, 10, 11, 11));
      expect(validarPartida(domingo, const []), isEmpty);
    });

    test('un día CERRADO (por ejemplo un festivo que se quite de la lista) no se agenda', () {
      final domingo = _p('Shiatsu', DateTime(2026, 10, 11, 11));
      final c = validarPartida(domingo, const [], diasAbiertos: const {1, 2, 3, 4, 5, 6});
      expect(c.single.mensaje, contains('cerrado'));
      expect(c.single.esDuro, isTrue);
    });

    test('la tolerancia es del horario, no cambia los huecos que se sugieren', () {
      final h = huecosDelDia(_s('Shiatsu'), _lunes, cabinasActivas: ['c1'], existentes: const []);
      expect(h.last.inicio, _a(17, 30)); // no se ofrece 17:45 aunque se permitiría con doble confirmación
    });
  });

  group('masajistas: mínimo y máximo', () {
    test('las parejas admiten 1 o 2 masajistas; Danza 4 Manos exige 2', () {
      for (final n in ['Esencia en Pareja', 'Encuentro de Energías', 'Corazón Espejo', 'Manos de Río']) {
        expect((_s(n).terapeutasMin, _s(n).terapeutas), (1, 2), reason: n);
      }
      expect((_s('Danza 4 Manos').terapeutasMin, _s('Danza 4 Manos').terapeutas), (2, 2));
      expect((_s('Shiatsu').terapeutasMin, _s('Shiatsu').terapeutas), (1, 1));
    });

    test('la partida guarda el mínimo y el máximo del momento', () {
      final p = _p('Esencia en Pareja', _a(11), personas: 2);
      expect((p.terapeutasMin, p.terapeutasRequeridos), (1, 2));
    });

    test('una pareja con 1 sola masajista es válida; con 3 no', () {
      expect(validarPartida(_p('Esencia en Pareja', _a(11), personal: ['ana'], personas: 2), const []), isEmpty);
      expect(
        _tipos(_p('Esencia en Pareja', _a(11), personal: ['ana', 'bea', 'car'], personas: 2), const []),
        {TipoConflicto.masajistasDeMas},
      );
    });
  });

  group('huecos del día', () {
    final shiatsu = _s('Shiatsu');
    final cabinas = ['c1', 'c2', 'c3', 'c4'];

    test('día vacío: de 10:00 a 17:30 cada 15 min, en las 4 cabinas', () {
      final h = huecosDelDia(shiatsu, _lunes, cabinasActivas: cabinas, existentes: const []);
      expect(h.first.inicio, _a(10));
      expect(h.last.inicio, _a(17, 30)); // 17:30 + 30 min = 18:00
      expect(h.length, 31);
      expect(h.every((x) => x.cabinasLibres.length == 4), isTrue);
    });

    test('con una cabina ocupada, la hora sigue disponible en las otras tres', () {
      final ocupada = _p('Masaje Relajante', _a(12), cabinas: ['c1']); // 12:00 a 13:05 con limpieza
      final h = huecosDelDia(shiatsu, _lunes, cabinasActivas: cabinas, existentes: [ocupada]);
      final a12 = h.firstWhere((x) => x.inicio == _a(12));
      expect(a12.cabinasLibres, ['c2', 'c3', 'c4']);
    });

    test('si todas las cabinas están ocupadas, esa hora desaparece', () {
      final todas = [for (final c in cabinas) _p('Masaje Relajante', _a(12), cabinas: [c])];
      final h = huecosDelDia(shiatsu, _lunes, cabinasActivas: cabinas, existentes: todas);
      expect(h.any((x) => x.inicio == _a(12)), isFalse);
      expect(h.any((x) => x.inicio == _a(12, 30)), isFalse);
      expect(h.any((x) => x.inicio == _a(13, 15)), isTrue); // 13:05 libre; primer paso de 15 min
    });

    test('una pareja en cabinas separadas necesita 2 libres', () {
      final pareja = _s('Esencia en Pareja');
      final tres = [for (final c in ['c1', 'c2', 'c3']) _p('Masaje Relajante', _a(12), cabinas: [c])];
      final conUna = huecosDelDia(pareja, _lunes,
          cabinasActivas: cabinas, existentes: tres, cabinasNecesarias: 2);
      expect(conUna.any((x) => x.inicio == _a(12)), isFalse); // solo queda 1 libre
      final sinSeparadas = huecosDelDia(pareja, _lunes, cabinasActivas: cabinas, existentes: tres);
      expect(sinSeparadas.any((x) => x.inicio == _a(12)), isTrue); // en una doble sí cabe
    });

    test('un servicio largo no ofrece horas en que ya no cabe antes del cierre', () {
      final h = huecosDelDia(_s('Eterna Armonía'), _lunes, cabinasActivas: cabinas, existentes: const []);
      expect(h.last.inicio, _a(16)); // 120 min: 16:00 a 18:00
    });

    test('el domingo hay huecos; un día cerrado no tiene', () {
      final abierto = huecosDelDia(shiatsu, DateTime(2026, 10, 11), cabinasActivas: cabinas, existentes: const []);
      expect(abierto, isNotEmpty);
      final cerrado = huecosDelDia(shiatsu, DateTime(2026, 10, 11),
          cabinasActivas: cabinas, existentes: const [], diasAbiertos: const {1, 2, 3, 4, 5, 6});
      expect(cerrado, isEmpty);
    });

    test('temazcal: ofrece horas libres y respeta el cupo de la sesión', () {
      final com = _s('Temazcal comunitario');
      final lleno = _p('Temazcal comunitario', _a(12), cabinas: const [], personas: 10);
      final h = huecosDelDia(com, _lunes, cabinasActivas: cabinas, existentes: [lleno], personas: 1);
      expect(h.any((x) => x.inicio == _a(12)), isFalse); // sesión llena
      expect(h.any((x) => x.inicio == _a(10)), isTrue);
    });
  });

  group('precio', () {
    test('fijo, por persona, por zona y según valoración', () {
      expect(calcularPrecio(_s('Shiatsu')), 35000);
      expect(calcularPrecio(_s('Esencia en Pareja'), personas: 2), 110000); // el precio ya es por la pareja
      expect(calcularPrecio(_s('Temazcal comunitario'), personas: 3), 150000);
      expect(calcularPrecio(_s('Drenaje Linfático'), zonas: 2), 80000);
      expect(calcularPrecio(_s('Drenaje Linfático')), 110000);
      expect(calcularPrecio(_s('Eliminación de verrugas y lunares')), 0);
    });

    test('la partida guarda el precio del momento: cambiar el catálogo no la mueve', () {
      final original = _s('Shiatsu');
      final p = Partida.deServicio(original, id: 'x', inicio: _a(10));
      final carito = original.copyWith(precioCentavos: () => 99900, duracionMin: 90);
      expect(carito.precioCentavos, 99900);
      expect(p.precioCentavos, 35000);
      expect(p.duracionMin, 30);
    });
  });

  group('estados de la reserva', () {
    Reserva nueva([EstadoReserva e = EstadoReserva.programada]) => Reserva(
      id: 'r',
      clienteId: 'cli',
      partidas: [_p('Shiatsu', _a(10)), _p('Facial Básico', _a(10, 40), cabinas: ['c2'])],
      creadaEn: _a(8),
      creadaPor: 'Recepción',
      estado: e,
    );

    test('ciclo normal hasta atendida', () {
      var r = nueva();
      for (final e in [EstadoReserva.confirmada, EstadoReserva.llego, EstadoReserva.enServicio, EstadoReserva.atendida]) {
        r = r.conEstado(e);
        expect(r.estado, e);
      }
    });

    test('no se puede saltar a atendida ni volver atrás', () {
      expect(() => nueva().conEstado(EstadoReserva.atendida), throwsA(isA<TransicionInvalida>()));
      expect(() => nueva(EstadoReserva.llego).conEstado(EstadoReserva.confirmada), throwsA(isA<TransicionInvalida>()));
    });

    test('cancelar exige motivo y lo guarda', () {
      expect(() => nueva().conEstado(EstadoReserva.cancelada), throwsA(isA<TransicionInvalida>()));
      expect(() => nueva().conEstado(EstadoReserva.cancelada, motivo: '   '), throwsA(isA<TransicionInvalida>()));
      final c = nueva().conEstado(EstadoReserva.cancelada, motivo: ' Cambió de planes ');
      expect(c.motivoCancelacion, 'Cambió de planes');
    });

    test('los estados finales no se modifican', () {
      for (final e in [EstadoReserva.atendida, EstadoReserva.cancelada, EstadoReserva.noAsistio]) {
        expect(() => nueva(e).conEstado(EstadoReserva.confirmada), throwsA(isA<TransicionInvalida>()), reason: e.name);
      }
    });

    test('cancelada y no asistió liberan el lugar; el resto lo ocupa', () {
      expect(EstadoReserva.values.where((e) => !e.ocupa), [EstadoReserva.cancelada, EstadoReserva.noAsistio]);
    });

    test('total, inicio y fin se calculan de las partidas', () {
      final r = nueva();
      expect(r.totalCentavos, 35000 + 35000);
      expect(r.inicio, _a(10));
      expect(r.fin, _a(11, 10)); // facial de 30 min que empieza 10:40
    });
  });

  group('varios servicios seguidos de un mismo cliente', () {
    // Masaje Relajante 10:00–10:55 en la cabina 1 (con limpieza hasta 11:05) y luego un Facial Profundo.
    final masaje = _p('Masaje Relajante', _a(10));

    test('en la misma cabina, el siguiente puede empezar justo al terminar: el cliente no se va, no hay limpieza', () {
      final facial = _p('Facial Profundo', _a(10, 55)); // cabina 1, empieza a las 10:55
      // Entre dos reservas DISTINTAS, esa cabina todavía está en limpieza hasta las 11:05...
      expect(_tipos(facial, [masaje]), {TipoConflicto.cabinaOcupada});
      // ...pero entre servicios de la MISMA reserva no estorba.
      expect(validarPartida(facial, const [], hermanas: [masaje]), isEmpty);
    });

    test('en otra cabina también cabe, justo al terminar', () {
      final facial = _p('Facial Profundo', _a(10, 55), cabinas: ['c2']);
      expect(validarPartida(facial, const [], hermanas: [masaje]), isEmpty);
    });

    test('con una pausa en medio tampoco hay problema', () {
      final facial = _p('Facial Profundo', _a(11, 15));
      expect(validarPartida(facial, const [], hermanas: [masaje]), isEmpty);
    });

    test('dos servicios del mismo cliente no pueden traslaparse, ni en la misma cabina ni en otra', () {
      final misma = _p('Facial Profundo', _a(10, 30));
      final otra = _p('Facial Profundo', _a(10, 30), cabinas: ['c2']);
      for (final f in [misma, otra]) {
        final c = validarPartida(f, const [], hermanas: [masaje]);
        expect(c.map((x) => x.tipo), contains(TipoConflicto.clienteOcupado));
        expect(c.where((x) => x.tipo == TipoConflicto.clienteOcupado).every((x) => x.esDuro), isTrue);
      }
    });

    test('el mensaje dice qué servicio y a qué hora lo está atendiendo', () {
      final c = validarPartida(_p('Facial Profundo', _a(10, 30), cabinas: ['c2']), const [], hermanas: [masaje]);
      final m = c.firstWhere((x) => x.tipo == TipoConflicto.clienteOcupado).mensaje;
      expect(m, contains('Masaje Relajante'));
      expect(m, contains('10:00'));
      expect(m, contains('10:55'));
    });

    test('la cabina que se deja SÍ se limpia para los demás clientes', () {
      // El masaje ocupó la cabina 1 hasta las 11:05 (con limpieza); el cliente pasó a la 2.
      final otroCliente = _p('Shiatsu', _a(10, 58)); // cabina 1
      expect(_tipos(otroCliente, [masaje]), {TipoConflicto.cabinaOcupada});
    });

    test('una masajista puede dar los dos servicios seguidos (no se traslapan)', () {
      final a = _p('Masaje Relajante', _a(10), personal: ['ana']);
      final b = _p('Facial Profundo', _a(10, 55), personal: ['ana']);
      expect(validarPartida(b, const [], hermanas: [a]), isEmpty);
    });

    test('ni una partida contra sí misma ni sin hermanas cambia nada', () {
      expect(validarPartida(masaje, const [], hermanas: [masaje]), isEmpty);
      expect(validarPartida(masaje, const []), isEmpty);
    });
  });
}
