import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/agenda/motor_reservas.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/cabinas/cabinas.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/masajistas/personal.dart';
import 'package:patzoa/features/servicios/modelos_servicio.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';

final _lunes = DateTime(2026, 10, 12);
DateTime _a(int h, [int m = 0]) => DateTime(2026, 10, 12, h, m);

final _servicios = serviciosIniciales();
final _cabinas = cabinasIniciales();
final _personal = personalInicial();
final _clientes = clientesDemo(_lunes);
Servicio _s(String n) => _servicios.firstWhere((s) => s.nombre == n);

int _n = 0;
Reserva _r(
  String servicio,
  DateTime inicio, {
  List<int> cabinas = const [1],
  List<String> equipo = const [],
  int personas = 1,
  EstadoReserva estado = EstadoReserva.programada,
}) => Reserva(
  id: 'r${_n++}',
  clienteId: _clientes.first.id,
  creadaEn: _lunes,
  creadaPor: 'Recepción',
  estado: estado,
  partidas: [
    Partida.deServicio(
      _s(servicio),
      id: 'p${_n++}',
      inicio: inicio,
      cabinaIds: [for (final c in cabinas) _cabinas[c - 1].id],
      personalIds: [for (final e in equipo) _personal.firstWhere((p) => p.nombre == e).id],
      personas: personas,
    ),
  ],
);

void main() {
  group('reservas de demostración', () {
    final demo = reservasDemo(hoy: _lunes, servicios: _servicios, cabinas: _cabinas, personal: _personal, clientes: _clientes);

    test('hay 9 reservas y NINGUNA choca con otra (el demo debe respetar las propias reglas)', () async {
      expect(demo.length, 9);
      final repo = ReservasRepositoryFalso();
      for (final r in demo) {
        await repo.guardar(r); // lanzaría ReservaConConflicto si hubiera empalmes
      }
      expect((await repo.listar()).length, 9);
    });

    test('incluye los casos especiales: pareja en dos cabinas, 2 masajistas, sin asignar y temazcal', () {
      final espejo = demo.firstWhere((r) => r.partidas.single.servicioNombre == 'Corazón Espejo');
      expect(espejo.partidas.single.cabinaIds.length, 2);
      final danza = demo.firstWhere((r) => r.partidas.single.servicioNombre == 'Danza 4 Manos');
      expect(danza.partidas.single.personalIds.length, 2);
      final facial = demo.firstWhere((r) => r.partidas.single.servicioNombre == 'Facial Profundo');
      expect(facial.partidas.single.personalIds, isEmpty);
      final temazcal = demo.where((r) => r.partidas.single.lugar == Lugar.temazcal);
      expect(temazcal.fold<int>(0, (a, r) => a + r.partidas.single.personas), 5);
    });

    test('si el catálogo cambia y falta algo, la semilla omite esa reserva en vez de romper', () {
      final sinShiatsu = reservasDemo(
        hoy: _lunes,
        servicios: _servicios.where((s) => s.nombre != 'Masaje Relajante').toList(),
        cabinas: _cabinas,
        personal: _personal,
        clientes: _clientes,
      );
      expect(sinShiatsu.length, 8);
    });
  });

  group('crear y mover', () {
    test('rechaza una reserva que empalma la cabina, y no la guarda', () async {
      final repo = ReservasRepositoryFalso(iniciales: [_r('Masaje Relajante', _a(10))]);
      await expectLater(
        repo.guardar(_r('Shiatsu', _a(10, 30))),
        throwsA(isA<ReservaConConflicto>().having((e) => e.conflictos.single.tipo, 'tipo', TipoConflicto.cabinaOcupada)),
      );
      expect((await repo.listar()).length, 1);
    });

    test('junta todos los conflictos en un solo error', () async {
      final base = _r('Masaje Relajante', _a(10), equipo: ['Ana Torres']);
      final repo = ReservasRepositoryFalso(iniciales: [base]);
      // Misma cabina y misma masajista, a la vez.
      final mala = _r('Shiatsu', _a(10, 20), equipo: ['Ana Torres']);
      await expectLater(
        repo.guardar(mala),
        throwsA(
          isA<ReservaConConflicto>().having(
            (e) => e.conflictos.map((c) => c.tipo).toSet(),
            'tipos',
            {TipoConflicto.cabinaOcupada, TipoConflicto.masajistaOcupada},
          ),
        ),
      );
    });

    test('una reserva cancelada libera la cabina', () async {
      final base = _r('Masaje Relajante', _a(10));
      final repo = ReservasRepositoryFalso(iniciales: [base]);
      await repo.guardar(base.conEstado(EstadoReserva.cancelada, motivo: 'Cambió de planes'));
      await repo.guardar(_r('Shiatsu', _a(10, 15))); // ya no hay choque
      expect((await repo.listar()).length, 2);
    });

    test('mover una reserva a un hueco libre funciona; a uno ocupado, no', () async {
      final a = _r('Masaje Relajante', _a(10));
      final b = _r('Masaje Relajante', _a(12));
      final repo = ReservasRepositoryFalso(iniciales: [a, b]);

      Reserva moverA(DateTime inicio) => a.copyWith(partidas: [a.partidas.single.copyWith(inicio: inicio)]);

      // 10:40 + 55 min + 10 de limpieza = 11:45: cabe antes de las 12:00.
      await repo.guardar(moverA(_a(10, 40)));
      expect((await repo.listar()).firstWhere((r) => r.id == a.id).inicio, _a(10, 40));

      // 11:10 + 65 min = 12:15: invade a la de las 12:00 y se rechaza, dejando la reserva donde estaba.
      await expectLater(repo.guardar(moverA(_a(11, 10))), throwsA(isA<ReservaConConflicto>()));
      expect((await repo.listar()).firstWhere((r) => r.id == a.id).inicio, _a(10, 40));
    });
  });

  group('estados', () {
    test('avanza por el ciclo y se guarda', () async {
      final base = _r('Shiatsu', _a(10));
      final repo = ReservasRepositoryFalso(iniciales: [base]);
      var actual = base;
      for (final e in [EstadoReserva.confirmada, EstadoReserva.llego, EstadoReserva.enServicio, EstadoReserva.atendida]) {
        actual = actual.conEstado(e);
        await repo.guardar(actual);
      }
      expect((await repo.listar()).single.estado, EstadoReserva.atendida);
    });

    test('la base rechaza cancelar sin motivo aunque la pantalla lo permitiera', () async {
      final base = _r('Shiatsu', _a(10));
      final repo = ReservasRepositoryFalso(iniciales: [base]);
      final sinMotivo = base.copyWith(estado: EstadoReserva.cancelada);
      await expectLater(repo.guardar(sinMotivo), throwsA(isA<TransicionInvalida>()));
      expect((await repo.listar()).single.estado, EstadoReserva.programada);
    });

    test('la base rechaza saltos de estado y cambios a una reserva terminada', () async {
      final base = _r('Shiatsu', _a(10));
      final repo = ReservasRepositoryFalso(iniciales: [base]);
      await expectLater(repo.guardar(base.copyWith(estado: EstadoReserva.atendida)), throwsA(isA<TransicionInvalida>()));

      final atendida = base.copyWith(estado: EstadoReserva.enServicio).conEstado(EstadoReserva.atendida);
      final repo2 = ReservasRepositoryFalso(iniciales: [atendida]);
      await expectLater(repo2.guardar(atendida.copyWith(notas: 'otra cosa')), throwsA(isA<TransicionInvalida>()));
    });

    test('"no asistió" libera la cabina para otra reserva', () async {
      final base = _r('Masaje Relajante', _a(10));
      final repo = ReservasRepositoryFalso(iniciales: [base]);
      await repo.guardar(base.conEstado(EstadoReserva.noAsistio));
      await repo.guardar(_r('Shiatsu', _a(10, 15)));
      expect((await repo.listar()).length, 2);
    });
  });

  group('carga inicial', () {
    test('dos lecturas a la vez durante la carga reciben la misma lista completa (no una vacía)', () async {
      final repo = ReservasRepositoryFalso(
        semilla: () async {
          // Una carga lenta, como la de cualquier repositorio real.
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return [_r('Shiatsu', _a(10)), _r('Shiatsu', _a(12))];
        },
      );
      final resultados = await Future.wait([repo.listar(), repo.listar(), repo.listar()]);
      expect(resultados.map((l) => l.length), [2, 2, 2]);
      // Y la semilla no se vuelve a cargar: sigue habiendo solo 2.
      expect((await repo.listar()).length, 2);
    });
  });

  group('reservas encadenadas', () {
    Reserva cadena(List<(String, DateTime, List<int>)> pasos, {String id = 'cadena'}) => Reserva(
      id: id,
      clienteId: _clientes.first.id,
      creadaEn: _lunes,
      creadaPor: 'Recepción',
      partidas: [
        for (final (servicio, inicio, cabinas) in pasos)
          Partida.deServicio(
            _s(servicio),
            id: 'p${_n++}',
            inicio: inicio,
            cabinaIds: [for (final c in cabinas) _cabinas[c - 1].id],
          ),
      ],
    );

    test('un masaje y luego un facial, seguidos en la misma cabina, se guardan', () async {
      final repo = ReservasRepositoryFalso();
      final r = cadena([('Masaje Relajante', _a(10), [1]), ('Facial Profundo', _a(10, 55), [1])]);
      await repo.guardar(r);
      final guardada = (await repo.listar()).single;
      expect(guardada.partidas.length, 2);
      expect(guardada.totalCentavos, 60000 + 50000); // el precio es la suma
      expect(guardada.inicio, _a(10));
      expect(guardada.fin, _a(11, 35));
    });

    test('un servicio traslapado con otro de la misma reserva se rechaza con su motivo', () async {
      final repo = ReservasRepositoryFalso();
      final r = cadena([('Masaje Relajante', _a(10), [1]), ('Facial Profundo', _a(10, 30), [2])]);
      await expectLater(
        repo.guardar(r),
        throwsA(isA<ReservaConConflicto>().having((e) => e.conflictos.map((c) => c.tipo), 'tipos', contains(TipoConflicto.clienteOcupado))),
      );
      expect(await repo.listar(), isEmpty);
    });

    test('otro cliente no puede usar la cabina que dejó la cadena hasta que se limpie', () async {
      final repo = ReservasRepositoryFalso();
      await repo.guardar(cadena([('Masaje Relajante', _a(10), [1]), ('Facial Profundo', _a(10, 55), [2])]));
      // La cabina 1 queda lista a las 11:05.
      await expectLater(repo.guardar(_r('Shiatsu', _a(10, 58))), throwsA(isA<ReservaConConflicto>()));
      await repo.guardar(_r('Shiatsu', _a(11, 5)));
      expect((await repo.listar()).length, 2);
    });

    test('la cadena respeta a los demás: no se puede encimar a otra reserva', () async {
      final repo = ReservasRepositoryFalso(iniciales: [_r('Masaje Relajante', _a(11), cabinas: const [2])]);
      // El facial caería en la cabina 2 a las 10:55, pero ahí hay un masaje desde las 11:00.
      final r = cadena([('Masaje Relajante', _a(10), [1]), ('Facial Profundo', _a(10, 55), [2])]);
      await expectLater(repo.guardar(r), throwsA(isA<ReservaConConflicto>()));
    });

    test('cancelar la reserva libera TODAS las cabinas que usaba', () async {
      final repo = ReservasRepositoryFalso();
      final r = cadena([('Masaje Relajante', _a(10), [1]), ('Facial Profundo', _a(10, 55), [2])]);
      await repo.guardar(r);
      await repo.guardar(r.conEstado(EstadoReserva.cancelada, motivo: 'Cambió de planes'));
      await repo.guardar(_r('Shiatsu', _a(10, 10))); // cabina 1
      await repo.guardar(_r('Shiatsu', _a(11), cabinas: const [2]));
      expect((await repo.listar()).length, 3);
    });

    test('mover solo el segundo servicio de la cadena revisa ese y no se queja de lo demás', () async {
      final repo = ReservasRepositoryFalso();
      final r = cadena([('Masaje Relajante', _a(10), [1]), ('Facial Profundo', _a(10, 55), [1])]);
      await repo.guardar(r);
      final movida = r.copyWith(partidas: [r.partidas[0], r.partidas[1].copyWith(inicio: _a(11, 30))]);
      await repo.guardar(movida);
      expect((await repo.listar()).single.partidas[1].inicio, _a(11, 30));
      // Y moverlo encima del primero se rechaza.
      final mala = movida.copyWith(partidas: [movida.partidas[0], movida.partidas[1].copyWith(inicio: _a(10, 20))]);
      await expectLater(repo.guardar(mala), throwsA(isA<ReservaConConflicto>()));
    });
  });
}
