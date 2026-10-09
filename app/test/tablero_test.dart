import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/features/agenda/modelos_reserva.dart';
import 'package:patzoa/features/agenda/reservas_repository.dart';
import 'package:patzoa/features/cabinas/cabinas.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/features/home/tablero.dart';
import 'package:patzoa/features/masajistas/personal.dart';
import 'package:patzoa/features/pagos/movimientos.dart';
import 'package:patzoa/features/servicios/modelos_servicio.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';

// Lunes 12 de octubre de 2026. Las reservas de demostración caen ese día.
final _lunes = DateTime(2026, 10, 12);
DateTime _a(int h, [int m = 0]) => DateTime(2026, 10, 12, h, m);

final _servicios = serviciosIniciales();
final _cabinas = cabinasIniciales();
final _personal = personalInicial();
final _clientes = clientesDemo(_lunes);
final _reservas = reservasDemo(hoy: _lunes, servicios: _servicios, cabinas: _cabinas, personal: _personal, clientes: _clientes);
final _movimientos = movimientosDemo(hoy: _lunes, reservas: _reservas);
final _nombres = {for (final c in _clientes) c.id: c.nombre};

Servicio _s(String n) => _servicios.firstWhere((s) => s.nombre == n);

int _n = 0;
Reserva _r(
  String servicio,
  DateTime inicio, {
  List<int> cabinas = const [1],
  int personas = 1,
  EstadoReserva estado = EstadoReserva.programada,
  List<String> equipo = const [],
  String cliente = 'Lucía Hernández',
}) => Reserva(
  id: 'r${_n++}',
  clienteId: _clientes.firstWhere((c) => c.nombre == cliente).id,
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

List<InfoEspacio> _espacios(DateTime ahora, [Iterable<Reserva>? reservas]) =>
    infoEspacios(ahora: ahora, cabinas: _cabinas, reservas: reservas ?? _reservas, nombresClientes: _nombres);

void main() {
  group('cabinas y temazcal ahora', () {
    // Relajante: 10:00 a 10:55, limpieza hasta 11:05.
    final unaSola = [_r('Masaje Relajante', _a(10))];

    test('devuelve las cabinas en orden y el temazcal al final', () {
      final e = _espacios(_a(9), const []);
      expect(e.map((x) => x.nombre), ['Cabina 1', 'Cabina 2', 'Cabina 3', 'Cabina 4', 'Temazcal']);
      expect(e.last.esTemazcal, isTrue);
      expect(e.every((x) => x.estado == EstadoEspacio.libre), isTrue);
    });

    test('antes de la reserva está libre y avisa a qué hora llega la siguiente', () {
      final c1 = _espacios(_a(9, 59), unaSola).first;
      expect(c1.estado, EstadoEspacio.libre);
      expect(c1.siguiente, _a(10));
    });

    test('durante el servicio está ocupada hasta que termina, y dice quién la ocupa', () {
      final c1 = _espacios(_a(10, 30), unaSola).first;
      expect(c1.estado, EstadoEspacio.ocupado);
      expect(c1.hasta, _a(10, 55));
      expect(c1.detalle, 'Masaje Relajante · Lucía Hernández');
    });

    test('al terminar el servicio sigue sin estar lista: en limpieza hasta que acaba', () {
      final c1 = _espacios(_a(10, 55), unaSola).first;
      expect(c1.estado, EstadoEspacio.limpieza);
      expect(c1.hasta, _a(11, 5));
      expect(c1.detalle, isNull); // ya no hay cliente
    });

    test('pasada la limpieza queda libre', () {
      expect(_espacios(_a(11, 5), unaSola).first.estado, EstadoEspacio.libre);
    });

    test('una reserva cancelada o sin asistencia no ocupa nada', () {
      final cancelada = [unaSola.first.conEstado(EstadoReserva.cancelada, motivo: 'x')];
      expect(_espacios(_a(10, 30), cancelada).first.estado, EstadoEspacio.libre);
      expect(_espacios(_a(10, 30), [unaSola.first.conEstado(EstadoReserva.noAsistio)]).first.estado, EstadoEspacio.libre);
    });

    test('la siguiente reserva solo cuenta si es del mismo día', () {
      final manana = [_r('Shiatsu', DateTime(2026, 10, 13, 10))];
      expect(_espacios(_a(9), manana).first.siguiente, isNull);
    });

    test('una pareja en cabinas separadas ocupa las dos', () {
      final pareja = [_r('Esencia en Pareja', _a(12), cabinas: [3, 4], personas: 2)];
      final e = _espacios(_a(12, 30), pareja);
      expect([e[2].estado, e[3].estado], [EstadoEspacio.ocupado, EstadoEspacio.ocupado]);
      expect([e[0].estado, e[1].estado], [EstadoEspacio.libre, EstadoEspacio.libre]);
    });

    test('el temazcal en sesión grupal dice cuántas personas lleva', () {
      final t = _espacios(_a(16, 30)).last;
      expect(t.estado, EstadoEspacio.ocupado);
      expect(t.detalle, 'Temazcal comunitario · 5 personas');
      expect(t.hasta, _a(17, 20));
    });

    test('día de demostración a las 12:30: Cabina 1 ocupada; las demás, libres', () {
      final e = _espacios(_a(12, 30));
      expect(e[0].estado, EstadoEspacio.ocupado);
      expect(e[0].hasta, _a(13, 20));
      expect(e[0].detalle, 'Masaje Tejido Profundo · Jorge Medina');
      expect(e[1].estado, EstadoEspacio.libre);
      expect(e[1].siguiente, _a(14)); // Facial Profundo
      expect(e[2].estado, EstadoEspacio.libre); // el Sueco terminó 12:10 y su limpieza 12:20
      expect(e[3].siguiente, _a(13)); // Danza 4 Manos
      expect(e[4].siguiente, _a(16)); // sesión de temazcal
    });

    test('a las 12:15 la Cabina 3 sigue en limpieza', () {
      final c3 = _espacios(_a(12, 15))[2];
      expect(c3.estado, EstadoEspacio.limpieza);
      expect(c3.hasta, _a(12, 20));
    });
  });

  group('la cola del día', () {
    test('ordena por fase (en servicio, esperando, por llegar) y luego por hora', () {
      final cola = colaDelDia(_a(12, 30), _reservas);
      expect(cola.map((x) => x.fase).toSet(), {FaseCola.esperando, FaseCola.porLlegar});
      expect(cola.first.fase, FaseCola.esperando);
      expect(cola.first.partida.servicioNombre, 'Masaje Sueco'); // Marco ya llegó
      final porLlegar = cola.where((x) => x.fase == FaseCola.porLlegar).map((x) => x.partida.inicio).toList();
      expect(porLlegar, [...porLlegar]..sort());
      expect(cola.length, 9);
    });

    test('quien está en servicio va primero', () {
      final reservas = [
        _r('Shiatsu', _a(14), cabinas: [2]),
        _r('Masaje Relajante', _a(12), estado: EstadoReserva.enServicio),
        _r('Masaje Sueco', _a(12, 20), cabinas: [3], estado: EstadoReserva.llego),
      ];
      final cola = colaDelDia(_a(12, 30), reservas);
      expect(cola.map((x) => x.fase), [FaseCola.enServicio, FaseCola.esperando, FaseCola.porLlegar]);
    });

    test('mide los minutos que faltan y marca como retrasada a quien ya debió llegar', () {
      final cola = colaDelDia(_a(12, 30), [
        _r('Shiatsu', _a(12, 0)), // 30 min tarde
        _r('Shiatsu', _a(13, 0), cabinas: [2]), // en 30 min
      ]);
      expect(cola[0].minutos, -30);
      expect(cola[0].retrasada, isTrue);
      expect(cola[1].minutos, 30);
      expect(cola[1].retrasada, isFalse);
    });

    test('lo que ya terminó, se canceló o es de otro día no hace cola', () {
      final reservas = [
        _r('Shiatsu', _a(10), estado: EstadoReserva.atendida),
        _r('Shiatsu', _a(11), cabinas: [2]).conEstado(EstadoReserva.cancelada, motivo: 'x'),
        _r('Shiatsu', _a(11), cabinas: [3]).conEstado(EstadoReserva.noAsistio),
        _r('Shiatsu', DateTime(2026, 10, 13, 10)),
      ];
      expect(colaDelDia(_a(12), reservas), isEmpty);
    });
  });

  group('resumen del día', () {
    final r = resumenDelDia(dia: _lunes, reservas: _reservas, movimientos: _movimientos, cabinasActivas: 4);

    test('cuenta las reservas por estado', () {
      expect(r.reservas, 9);
      expect(r.atendidas, 0);
      expect(r.enServicio, 0);
      expect(r.esperando, 1);
      expect(r.porLlegar, 8);
      expect(r.canceladas, 0);
    });

    test('marca las que aún necesitan masajista', () {
      expect(r.sinMasajista, 1); // el Facial Profundo de Paola
    });

    test('la ocupación es minutos de cabina entre los que ofrecen todas las cabinas', () {
      // 55 + 80 + 60 + 40 + 70 + 60 + 80x2 (pareja en dos cabinas) = 525 de 4 x 480 = 1920
      expect(r.ocupacion, closeTo(525 / 1920, 1e-9));
    });

    test('cuenta cuánto falta por cobrar: todas menos la pareja que ya pagó', () {
      expect(r.conSaldo, 8);
      expect(r.saldoCentavos, 640000);
    });

    test('las canceladas no cuentan como reservas ni tienen saldo, pero se muestran aparte', () {
      final relajante = _reservas.firstWhere((x) => x.partidas.first.servicioNombre == 'Masaje Tejido Profundo');
      final con = [for (final x in _reservas) if (x.id == relajante.id) x.conEstado(EstadoReserva.cancelada, motivo: 'x') else x];
      final c = resumenDelDia(dia: _lunes, reservas: con, movimientos: _movimientos, cabinasActivas: 4);
      expect(c.reservas, 8);
      expect(c.canceladas, 1);
      expect(c.conSaldo, 7);
      expect(c.saldoCentavos, 640000 - 80000);
    });

    test('una atendida que no pagó todo SÍ cuenta como saldo pendiente (es lo más importante cobrar)', () {
      final sueco = _reservas.firstWhere((x) => x.partidas.first.servicioNombre == 'Masaje Sueco');
      final con = [
        for (final x in _reservas)
          if (x.id == sueco.id) x.conEstado(EstadoReserva.enServicio).conEstado(EstadoReserva.atendida) else x,
      ];
      final c = resumenDelDia(dia: _lunes, reservas: con, movimientos: _movimientos, cabinasActivas: 4);
      expect(c.atendidas, 1);
      expect(c.conSaldo, 8);
      // Atendida ya no necesita masajista: lo que falte de asignación deja de ser pendiente.
      expect(c.esperando, 0);
    });

    test('una reserva atendida ya no se marca como "sin masajista"', () {
      final facial = _reservas.firstWhere((x) => x.partidas.first.servicioNombre == 'Facial Profundo');
      final con = [
        for (final x in _reservas)
          if (x.id == facial.id) x.conEstado(EstadoReserva.enServicio).conEstado(EstadoReserva.atendida) else x,
      ];
      expect(resumenDelDia(dia: _lunes, reservas: con, movimientos: _movimientos, cabinasActivas: 4).sinMasajista, 0);
    });

    test('un día sin reservas da ceros y no divide entre cero', () {
      final v = resumenDelDia(dia: DateTime(2026, 10, 14), reservas: _reservas, movimientos: _movimientos, cabinasActivas: 0);
      expect((v.reservas, v.ocupacion, v.conSaldo), (0, 0.0, 0));
    });

    test('con el precio por cotizar no se habla de saldo', () {
      final verruga = _r('Eliminación de verrugas y lunares', _a(12), cabinas: [2]);
      final v = resumenDelDia(dia: _lunes, reservas: [verruga], movimientos: const [], cabinasActivas: 4);
      expect(v.conSaldo, 0);
    });
  });

  group('top de servicios', () {
    test('ordena por cantidad y desempata por nombre', () {
      final top = topServicios(_reservas, desde: _lunes, hasta: DateTime(2026, 10, 13));
      expect(top.first.nombre, 'Temazcal comunitario'); // dos reservas
      expect(top.first.reservas, 2);
      expect(top.first.personas, 5);
      // El resto empata en 1 y va por orden alfabético.
      final resto = top.skip(1).map((x) => x.nombre).toList();
      expect(resto, [...resto]..sort());
    });

    test('respeta el límite', () {
      expect(topServicios(_reservas, desde: _lunes, hasta: DateTime(2026, 10, 13), limite: 3).length, 3);
    });

    test('no cuenta canceladas ni sin asistencia, y respeta el rango', () {
      final reservas = [
        _r('Shiatsu', _a(10)),
        _r('Shiatsu', _a(11), cabinas: [2]),
        _r('Shiatsu', _a(12), cabinas: [3]).conEstado(EstadoReserva.cancelada, motivo: 'x'),
        _r('Shiatsu', _a(13), cabinas: [4]).conEstado(EstadoReserva.noAsistio),
        _r('Shiatsu', DateTime(2026, 10, 14, 10)), // otro día
        _r('Facial Básico', _a(15)),
      ];
      final top = topServicios(reservas, desde: _lunes, hasta: DateTime(2026, 10, 13));
      expect(top.map((x) => (x.nombre, x.reservas)), [('Shiatsu', 2), ('Facial Básico', 1)]);
      final semana = topServicios(reservas, desde: _lunes, hasta: DateTime(2026, 10, 19));
      expect(semana.first, isA<TopServicio>().having((x) => x.reservas, 'reservas', 3));
    });

    test('las atendidas sí cuentan', () {
      final reservas = [_r('Shiatsu', _a(10), estado: EstadoReserva.atendida)];
      expect(topServicios(reservas, desde: _lunes, hasta: DateTime(2026, 10, 13)).single.reservas, 1);
    });

    test('sin reservas no hay top', () {
      expect(topServicios(const [], desde: _lunes, hasta: DateTime(2026, 10, 13)), isEmpty);
    });
  });

  group('duraciones en voz alta', () {
    test('minutos, horas exactas y horas con minutos', () {
      expect(etiquetaDuracion(0), '0 min');
      expect(etiquetaDuracion(45), '45 min');
      expect(etiquetaDuracion(59), '59 min');
      expect(etiquetaDuracion(60), '1 h');
      expect(etiquetaDuracion(150), '2 h 30 min');
      expect(etiquetaDuracion(437), '7 h 17 min');
    });
  });

  group('cumpleaños de hoy', () {
    test('encuentra a quien cumple hoy, por día y mes, sin importar el año', () {
      final c = cumpleanosDe(DateTime(2026, 10, 18), _clientes);
      expect(c.map((x) => x.nombre), ['Lucía Hernández']); // 18/10
      expect(cumpleanosDe(DateTime(2027, 10, 18), _clientes).length, 1);
      expect(cumpleanosDe(_lunes, _clientes), isEmpty);
    });

    test('un cliente archivado no sale', () {
      final archivados = [for (final c in _clientes) c.copyWith(activo: false)];
      expect(cumpleanosDe(DateTime(2026, 10, 18), archivados), isEmpty);
    });
  });
}
