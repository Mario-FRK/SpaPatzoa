import 'package:flutter/material.dart';

import '../../core/fechas.dart';
import '../../core/theme/app_theme.dart';
import '../servicios/modelos_servicio.dart';
import 'modelos_reserva.dart';
import 'motor_reservas.dart';

/// Resumen de un día para el calendario del mes.
class ResumenDia {
  const ResumenDia({this.reservas = 0, this.minutosCabina = 0});

  /// Reservas distintas (vivas) con servicio ese día.
  final int reservas;

  /// Minutos de cabina ocupados por servicios (no cuenta la limpieza ni el temazcal).
  final int minutosCabina;

  /// Qué tan llena estuvo la cabina, de 0 a 1: minutos ocupados entre los que ofrecen todas las
  /// cabinas activas en el horario de atención. Es una estimación para ver de un vistazo qué días
  /// están cargados, no un dato contable.
  double ocupacion(int cabinasActivas) {
    final disponibles = cabinasActivas * (Horario.cierreMin - Horario.aperturaMin);
    if (disponibles <= 0) return 0;
    return (minutosCabina / disponibles).clamp(0.0, 1.0);
  }
}

/// Calcula el resumen de cada día que tenga reservas vivas. La llave es la fecha sin hora.
Map<DateTime, ResumenDia> resumirPorDia(Iterable<Reserva> reservas) {
  final reservasPorDia = <DateTime, Set<String>>{};
  final minutos = <DateTime, int>{};
  for (final r in reservas) {
    if (!r.estado.ocupa) continue;
    for (final p in r.partidas) {
      final d = inicioDelDia(p.inicio);
      reservasPorDia.putIfAbsent(d, () => {}).add(r.id);
      if (p.lugar == Lugar.cabina) {
        // Una pareja en dos cabinas ocupa el doble de cabina durante el mismo tiempo.
        minutos[d] = (minutos[d] ?? 0) + p.duracionMin * (p.cabinaIds.isEmpty ? 1 : p.cabinaIds.length);
      }
    }
  }
  return {for (final d in reservasPorDia.keys) d: ResumenDia(reservas: reservasPorDia[d]!.length, minutosCabina: minutos[d] ?? 0)};
}

/// Calendario del mes: cada día muestra cuántas reservas tiene y qué tan llenas están las cabinas.
/// Tocar un día abre su vista de día.
class VistaMes extends StatelessWidget {
  const VistaMes({
    super.key,
    required this.mes,
    required this.resumenes,
    required this.cabinasActivas,
    required this.hoy,
    required this.alAbrirDia,
  });

  final DateTime mes;
  final Map<DateTime, ResumenDia> resumenes;
  final int cabinasActivas;
  final DateTime hoy;
  final void Function(DateTime dia) alAbrirDia;

  @override
  Widget build(BuildContext context) {
    final primero = DateTime(mes.year, mes.month, 1);
    final inicio = DateTime(primero.year, primero.month, 1 - (primero.weekday - 1)); // el lunes de esa semana
    final diasDelMes = DateTime(mes.year, mes.month + 1, 0).day;
    // Cuántas semanas (filas) hacen falta: los días en blanco antes del 1 más los días del mes.
    final filas = (((primero.weekday - 1) + diasDelMes) / 7).ceil();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(diasCortos[i], textAlign: TextAlign.center, style: context.metaStyle),
                ),
              ),
          ],
        ),
        for (var f = 0; f < filas; f++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: _Celda(
                    dia: DateTime(inicio.year, inicio.month, inicio.day + f * 7 + c),
                    delMes: DateTime(inicio.year, inicio.month, inicio.day + f * 7 + c).month == mes.month,
                    esHoy: mismoDia(DateTime(inicio.year, inicio.month, inicio.day + f * 7 + c), hoy),
                    resumen: resumenes[DateTime(inicio.year, inicio.month, inicio.day + f * 7 + c)] ?? const ResumenDia(),
                    cabinasActivas: cabinasActivas,
                    alTocar: alAbrirDia,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _Celda extends StatelessWidget {
  const _Celda({
    required this.dia,
    required this.delMes,
    required this.esHoy,
    required this.resumen,
    required this.cabinasActivas,
    required this.alTocar,
  });

  final DateTime dia;
  final bool delMes;
  final bool esHoy;
  final ResumenDia resumen;
  final int cabinasActivas;
  final void Function(DateTime) alTocar;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cerrado = !Horario.diasAbiertos.contains(dia.weekday);
    final ocupacion = resumen.ocupacion(cabinasActivas);
    final n = resumen.reservas;
    final etiqueta =
        '${formatearFechaLarga(dia)}: ${n == 0 ? 'sin reservas' : '$n reserva${n == 1 ? '' : 's'}, cabinas al ${(ocupacion * 100).round()}%'}';

    return Padding(
      padding: const EdgeInsets.all(2),
      child: Opacity(
        opacity: delMes ? 1 : 0.4,
        child: Semantics(
          label: etiqueta,
          button: true,
          child: Tooltip(
            message: etiqueta,
            child: Material(
              color: cerrado ? scheme.onSurface.withValues(alpha: 0.05) : Tokens.accent.withValues(alpha: n == 0 ? 0.04 : 0.1 + 0.2 * ocupacion),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Tokens.radius),
                side: BorderSide(color: esHoy ? Tokens.accent : scheme.outline.withValues(alpha: 0.3), width: esHoy ? 2 : 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => alTocar(dia),
                child: SizedBox(
                  height: 96,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${dia.day}', style: TextStyle(fontWeight: esHoy ? FontWeight.w900 : FontWeight.w700, fontSize: 15)),
                        const Spacer(),
                        if (n > 0) ...[
                          Text('$n reserva${n == 1 ? '' : 's'}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          // Barra de ocupación: cuánta cabina se usa ese día.
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ocupacion,
                              minHeight: 5,
                              backgroundColor: scheme.onSurface.withValues(alpha: 0.12),
                              valueColor: const AlwaysStoppedAnimation(Tokens.accent),
                            ),
                          ),
                          Text('${(ocupacion * 100).round()}% cabinas', style: context.metaStyle.copyWith(fontSize: 9)),
                        ] else
                          Text(cerrado ? 'Cerrado' : '', style: context.metaStyle.copyWith(fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
