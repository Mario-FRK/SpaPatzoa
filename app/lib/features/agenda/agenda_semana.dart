import 'package:flutter/material.dart';

import '../../core/fechas.dart';
import '../../core/theme/app_theme.dart';
import '../clientes/clientes.dart';
import 'agenda_comun.dart';
import 'modelos_reserva.dart';
import 'motor_reservas.dart';
import 'reserva_detalle.dart';

/// Escala de la semana: más apretada que la del día para que quepa el día completo con 6 columnas.
const _ppm = 1.2;
const _finVistaMin = Horario.cierreMin + 30;
const _anchoGutter = 52.0;
const _altoEncabezado = 58.0;
const _anchoMinDia = 130.0;

double _y(int minutoDelDia) => (minutoDelDia - Horario.aperturaMin) * _ppm;

/// Semana de lunes a domingo (un día CERRADO solo se muestra si, aun así, tiene reservas): cada día es una
/// columna con sus reservas a su altura de reloj. Las que coinciden en el tiempo (en cabinas
/// distintas) van una al lado de la otra. Tocar el encabezado de un día abre su vista de día.
class VistaSemana extends StatelessWidget {
  const VistaSemana({
    super.key,
    required this.lunes,
    required this.reservas,
    required this.clientes,
    required this.hoy,
    required this.alAbrirDia,
    required this.alAbrir,
    required this.alTocarHueco,
  });

  final DateTime lunes;
  final List<Reserva> reservas;
  final Map<String, Cliente> clientes;
  final DateTime hoy;
  final void Function(DateTime dia) alAbrirDia;
  final void Function(PiezaAgenda pieza) alAbrir;
  final void Function(DateTime dia, int minuto) alTocarHueco;

  List<PiezaAgenda> _piezasDe(DateTime dia) => agruparPiezas([
    for (final r in reservas)
      if (r.estado.ocupa)
        for (final p in r.partidas)
          if (mismoDia(p.inicio, dia)) (r, p),
  ]);

  @override
  Widget build(BuildContext context) {
    final todos = [for (var i = 0; i < 7; i++) DateTime(lunes.year, lunes.month, lunes.day + i)];
    final piezasPorDia = {for (final d in todos) d: _piezasDe(d)};
    // Un día cerrado solo se muestra si, aun así, hay algo agendado.
    final dias = [for (final d in todos) if (Horario.diasAbiertos.contains(d.weekday) || piezasPorDia[d]!.isNotEmpty) d];

    return LayoutBuilder(
      builder: (context, c) {
        final colW = ((c.maxWidth - _anchoGutter) / dias.length).clamp(_anchoMinDia, double.infinity);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: _anchoGutter + colW * dias.length,
            height: c.maxHeight,
            child: Column(
              children: [
                SizedBox(
                  height: _altoEncabezado,
                  child: Row(
                    children: [
                      const SizedBox(width: _anchoGutter),
                      for (final d in dias)
                        SizedBox(
                          width: colW,
                          child: _EncabezadoDia(dia: d, esHoy: mismoDia(d, hoy), cuantas: _cuantas(piezasPorDia[d]!), alTocar: () => alAbrirDia(d)),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 10, bottom: 96),
                    child: SizedBox(
                      height: (_finVistaMin - Horario.aperturaMin) * _ppm,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _Horas(),
                          for (final d in dias)
                            SizedBox(
                              width: colW,
                              child: _ColumnaSemana(
                                dia: d,
                                carriles: repartirCarriles(piezasPorDia[d]!),
                                clientes: clientes,
                                alAbrir: alAbrir,
                                alTocarHueco: (min) => alTocarHueco(d, min),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  int _cuantas(List<PiezaAgenda> piezas) => {for (final p in piezas) for (final r in p.reservas) r.id}.length;
}

class _EncabezadoDia extends StatelessWidget {
  const _EncabezadoDia({required this.dia, required this.esHoy, required this.cuantas, required this.alTocar});
  final DateTime dia;
  final bool esHoy;
  final int cuantas;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final cerrado = !Horario.diasAbiertos.contains(dia.weekday);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: Tokens.accent.withValues(alpha: esHoy ? 0.3 : Tokens.fillAlpha),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.radius),
          side: BorderSide(color: esHoy ? Tokens.accent : Tokens.accent.withValues(alpha: Tokens.borderAlpha), width: esHoy ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Tooltip(
            message: 'Ver el día ${formatearFechaLarga(dia)}',
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('${diasCortos[dia.weekday - 1]} ${dia.day}', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  cerrado ? 'Cerrado' : (cuantas == 0 ? 'Sin reservas' : '$cuantas reserva${cuantas == 1 ? '' : 's'}'),
                  style: context.metaStyle.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Horas extends StatelessWidget {
  const _Horas();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _anchoGutter,
      child: Stack(
        children: [
          for (var m = Horario.aperturaMin; m <= _finVistaMin; m += 60)
            Positioned(top: _y(m) - 8, left: 0, right: 8, child: Text(formatearHora(m), textAlign: TextAlign.right, style: context.metaStyle)),
        ],
      ),
    );
  }
}

class _ColumnaSemana extends StatelessWidget {
  const _ColumnaSemana({
    required this.dia,
    required this.carriles,
    required this.clientes,
    required this.alAbrir,
    required this.alTocarHueco,
  });

  final DateTime dia;
  final List<PiezaEnCarril> carriles;
  final Map<String, Cliente> clientes;
  final void Function(PiezaAgenda) alAbrir;
  final void Function(int minuto) alTocarHueco;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final linea = scheme.outline;
    final cerrado = !Horario.diasAbiertos.contains(dia.weekday);
    return LayoutBuilder(
      builder: (context, c) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final minuto = Horario.aperturaMin + (d.localPosition.dy / _ppm / 15).round() * 15;
          alTocarHueco(minuto.clamp(Horario.aperturaMin, Horario.cierreMin));
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: cerrado ? scheme.onSurface.withValues(alpha: 0.05) : null,
            border: Border.symmetric(vertical: BorderSide(color: linea.withValues(alpha: 0.25))),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: _y(Horario.cierreMin),
                left: 0,
                right: 0,
                bottom: 0,
                child: ColoredBox(color: scheme.onSurface.withValues(alpha: 0.05)),
              ),
              for (var m = Horario.aperturaMin; m <= _finVistaMin; m += 60)
                Positioned(top: _y(m), left: 0, right: 0, height: 1, child: ColoredBox(color: linea.withValues(alpha: 0.3))),
              for (final pc in carriles)
                Positioned(
                  top: _y(Horario.minutosDelDia(pc.pieza.partida.inicio)),
                  left: c.maxWidth / pc.carriles * pc.carril + 1,
                  width: c.maxWidth / pc.carriles - 2,
                  height: (pc.pieza.partida.duracionMin * _ppm).clamp(26.0, double.infinity),
                  child: _BloqueSemana(pieza: pc.pieza, clientes: clientes, estrecho: pc.carriles > 2, alTocar: () => alAbrir(pc.pieza)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BloqueSemana extends StatelessWidget {
  const _BloqueSemana({required this.pieza, required this.clientes, required this.estrecho, required this.alTocar});
  final PiezaAgenda pieza;
  final Map<String, Cliente> clientes;
  final bool estrecho;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final p = pieza.partida;
    final r = pieza.reservas.first;
    final estilo = estiloDeEstado(context, r.estado);
    final primerNombre = (clientes[r.clienteId]?.nombre ?? 'Cliente').split(' ').first;
    final titulo = pieza.esSesion ? '${p.servicioNombre} · ${pieza.personas}/${p.capacidad}' : p.servicioNombre;
    final detalle = pieza.esSesion ? '${pieza.reservas.length} reserva${pieza.reservas.length == 1 ? '' : 's'}' : primerNombre;
    final hora = '${horaLocal(p.inicio)}–${horaLocal(p.fin)}';
    final cuerpo = TextStyle(fontSize: 10, color: estilo.texto);

    return Tooltip(
      message: '$titulo\n$detalle\n$hora · ${r.estado.etiqueta}',
      child: Material(
        color: estilo.relleno,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6), side: BorderSide(color: estilo.borde)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            child: ClipRect(
              child: estrecho
                  // Cuando hay muchas a la vez no caben textos: el ícono de estado y la hora; el resto, en el tooltip y al tocar.
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Icon(iconoEstado(r.estado), size: 12, color: estilo.texto), Text(horaLocal(p.inicio), style: cuerpo)],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(iconoEstado(r.estado), size: 11, color: estilo.texto),
                            const SizedBox(width: 3),
                            Expanded(child: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: cuerpo.copyWith(fontWeight: FontWeight.w700))),
                          ],
                        ),
                        Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: cuerpo),
                        Text(hora, maxLines: 1, overflow: TextOverflow.ellipsis, style: cuerpo.copyWith(fontSize: 9)),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
