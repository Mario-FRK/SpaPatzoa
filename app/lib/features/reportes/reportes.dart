import '../../core/fechas.dart';
import '../agenda/modelos_reserva.dart';
import '../pagos/movimientos.dart';
import '../servicios/modelos_servicio.dart' show Lugar;

/// Qué se pidió ver: un rango de fechas (obligatorio, es el filtro principal) y, si se quiere,
/// una masajista, una cabina o un servicio. [hasta] es INCLUSIVO (el día completo).
class FiltroReporte {
  const FiltroReporte({required this.desde, required this.hasta, this.personalId, this.cabinaId, this.servicioId});

  final DateTime desde;
  final DateTime hasta;
  final String? personalId;
  final String? cabinaId;
  final String? servicioId;

  bool get hayFiltroFino => personalId != null || cabinaId != null || servicioId != null;
}

/// Una línea del reporte: un servicio ya atendido. Un servicio con dos masajistas (o dos
/// cabinas) sigue siendo UNA línea; al agrupar, su importe se reparte entre ellas.
class LineaReporte {
  const LineaReporte({required this.reserva, required this.partida});
  final Reserva reserva;
  final Partida partida;
}

/// Cantidad e importe de un grupo (un servicio, una masajista, una cabina).
class Subtotal {
  const Subtotal({required this.nombre, required this.servicios, required this.centavos});
  final String nombre;
  final int servicios;
  final int centavos;
}

/// Cómo se agrupan las barras de la gráfica según lo largo del rango: barras de más de un par de
/// docenas dejan de leerse, así que los rangos largos se juntan por semana o por mes.
enum Agrupacion {
  dia('día'),
  semana('semana'),
  mes('mes');

  const Agrupacion(this.etiqueta);
  final String etiqueta;
}

/// Una barra de la gráfica: lo atendido entre [desde] y [hasta] (ambos inclusive).
class Periodo {
  const Periodo({required this.desde, required this.hasta, required this.centavos, required this.servicios});
  final DateTime desde;
  final DateTime hasta;
  final int centavos;
  final int servicios;
}

/// Agrupación según los días del rango: hasta 45 días, por día; hasta 26 semanas, por semana; más, por mes.
Agrupacion agrupacionPara(DateTime desde, DateTime hasta) {
  final dias = DateTime(hasta.year, hasta.month, hasta.day).difference(DateTime(desde.year, desde.month, desde.day)).inDays + 1;
  if (dias <= 45) return Agrupacion.dia;
  if (dias <= 26 * 7) return Agrupacion.semana;
  return Agrupacion.mes;
}

/// Los periodos del rango, TODOS (también los que no tuvieron nada: un día sin servicios es un dato, no un hueco).
List<Periodo> periodosDe(Iterable<LineaReporte> lineas, DateTime desde, DateTime hasta, Agrupacion g) {
  final d0 = inicioDelDia(desde);
  final d1 = inicioDelDia(hasta);
  final limites = <(DateTime, DateTime)>[];
  var ini = d0;
  while (!ini.isAfter(d1)) {
    final DateTime finNatural = switch (g) {
      Agrupacion.dia => ini,
      // El lunes puede caer en el mes anterior: el domingo se calcula desde la fecha completa del lunes.
      Agrupacion.semana => () {
        final lunes = inicioDeSemana(ini);
        return DateTime(lunes.year, lunes.month, lunes.day + 6);
      }(),
      Agrupacion.mes => DateTime(ini.year, ini.month + 1, 0),
    };
    final fin = finNatural.isAfter(d1) ? d1 : finNatural;
    limites.add((ini, fin));
    ini = DateTime(fin.year, fin.month, fin.day + 1);
  }
  return [
    for (final (a, b) in limites)
      () {
        final dentro = [
          for (final l in lineas)
            if (!inicioDelDia(l.partida.inicio).isBefore(a) && !inicioDelDia(l.partida.inicio).isAfter(b)) l,
        ];
        return Periodo(
          desde: a,
          hasta: b,
          centavos: dentro.fold(0, (s, l) => s + l.partida.precioCentavos),
          servicios: dentro.length,
        );
      }(),
  ];
}

class ResultadoReporte {
  const ResultadoReporte({
    required this.agrupacion,
    required this.periodos,
    required this.lineas,
    required this.visitas,
    required this.totalCentavos,
    required this.porServicio,
    required this.porPersonal,
    required this.porCabina,
    required this.cobradoCentavos,
  });

  final Agrupacion agrupacion;
  final List<Periodo> periodos;
  final List<LineaReporte> lineas;

  /// Reservas distintas (una visita con dos servicios cuenta una vez).
  final int visitas;
  final int totalCentavos;
  final List<Subtotal> porServicio;
  final List<Subtotal> porPersonal;
  final List<Subtotal> porCabina;

  /// Lo cobrado (neto) de las visitas del reporte; nulo si hay filtro por masajista/cabina/servicio,
  /// porque los cobros son de la reserva completa y no se pueden partir por servicio sin inventar.
  final int? cobradoCentavos;

  int get servicios => lineas.length;
  int? get porCobrarCentavos => cobradoCentavos == null ? null : (totalCentavos - cobradoCentavos!).clamp(0, 1 << 40);
}

/// Reparte [centavos] en [n] partes enteras sin perder ni inventar centavos: el sobrante va a las primeras.
List<int> repartir(int centavos, int n) {
  if (n <= 0) return const [];
  final base = centavos ~/ n;
  final resto = centavos - base * n;
  return [for (var i = 0; i < n; i++) base + (i < resto ? 1 : 0)];
}

/// Arma el reporte. SOLO cuenta reservas "atendidas": lo programado o cancelado no es dinero ganado.
/// La fecha que cuenta es la del servicio (su hora de inicio), no la de captura.
ResultadoReporte armarReporte({
  required Iterable<Reserva> reservas,
  required Iterable<Movimiento> movimientos,
  required FiltroReporte filtro,
  required String Function(String) nombreCabina,
  required String Function(String) nombrePersonal,
}) {
  final desde = DateTime(filtro.desde.year, filtro.desde.month, filtro.desde.day);
  final hastaExcl = DateTime(filtro.hasta.year, filtro.hasta.month, filtro.hasta.day + 1);

  final lineas = <LineaReporte>[
    for (final r in reservas)
      if (r.estado == EstadoReserva.atendida)
        for (final p in r.partidas)
          if (!p.inicio.isBefore(desde) &&
              p.inicio.isBefore(hastaExcl) &&
              (filtro.servicioId == null || p.servicioId == filtro.servicioId) &&
              (filtro.personalId == null || p.personalIds.contains(filtro.personalId)) &&
              (filtro.cabinaId == null || p.cabinaIds.contains(filtro.cabinaId)))
          LineaReporte(reserva: r, partida: p),
  ]..sort((a, b) => a.partida.inicio.compareTo(b.partida.inicio));

  final porServicio = <String, (int, int)>{};
  final porPersonal = <String, (int, int)>{};
  final porCabina = <String, (int, int)>{};

  void sumar(Map<String, (int, int)> m, String clave, int centavos) {
    final a = m[clave] ?? (0, 0);
    m[clave] = (a.$1 + 1, a.$2 + centavos);
  }

  for (final l in lineas) {
    final p = l.partida;
    sumar(porServicio, p.servicioNombre, p.precioCentavos);

    // Con filtro por masajista/cabina solo se muestra ESA, para que el desglose cuadre con el filtro.
    final personal = filtro.personalId != null ? [filtro.personalId!] : p.personalIds;
    if (personal.isEmpty) {
      sumar(porPersonal, 'Sin asignar', p.precioCentavos);
    } else {
      // El importe se reparte entre TODAS las asignadas (no solo la filtrada) para no inflarlo.
      final partes = repartir(p.precioCentavos, p.personalIds.length);
      for (final id in personal) {
        sumar(porPersonal, nombrePersonal(id), partes[p.personalIds.indexOf(id)]);
      }
    }

    final cabinas = filtro.cabinaId != null ? [filtro.cabinaId!] : p.cabinaIds;
    if (p.cabinaIds.isEmpty) {
      sumar(porCabina, p.lugar == Lugar.temazcal ? 'Temazcal' : 'Sin cabina', p.precioCentavos);
    } else {
      final partes = repartir(p.precioCentavos, p.cabinaIds.length);
      for (final id in cabinas) {
        sumar(porCabina, nombreCabina(id), partes[p.cabinaIds.indexOf(id)]);
      }
    }
  }

  List<Subtotal> ordenar(Map<String, (int, int)> m) =>
      [for (final e in m.entries) Subtotal(nombre: e.key, servicios: e.value.$1, centavos: e.value.$2)]
        ..sort((a, b) {
          final c = b.centavos.compareTo(a.centavos);
          return c != 0 ? c : a.nombre.compareTo(b.nombre);
        });

  final ids = {for (final l in lineas) l.reserva.id};
  // La suma del total sale de las partidas elegidas (con filtro fino puede ser menos que la reserva completa).
  final total = lineas.fold<int>(0, (a, l) => a + l.partida.precioCentavos);
  final cobrado = filtro.hayFiltroFino ? null : ids.fold<int>(0, (a, id) => a + pagadoNeto(movimientos, id));

  final agrupacion = agrupacionPara(desde, filtro.hasta);
  return ResultadoReporte(
    agrupacion: agrupacion,
    periodos: periodosDe(lineas, desde, filtro.hasta, agrupacion),
    lineas: lineas,
    visitas: ids.length,
    totalCentavos: total,
    porServicio: ordenar(porServicio),
    porPersonal: ordenar(porPersonal),
    porCabina: ordenar(porCabina),
    cobradoCentavos: cobrado,
  );
}
