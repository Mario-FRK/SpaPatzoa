import 'package:flutter/material.dart';

import '../../core/fechas.dart';
import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import 'reportes.dart';

/// El verde del acento que se lee sobre la superficie actual (el oscuro sobre claro; el claro sobre oscuro).
Color colorBarra(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? Tokens.accentOnDark : Tokens.accent;

/// Ingresos atendidos por periodo: una barra por día (o semana, o mes si el rango es largo).
///
/// Decisiones de diseño: un solo color (es una sola medida, no hay nada que distinguir por tono); barras
/// delgadas con hueco entre ellas; extremo redondeado anclado a la base; sin cuadrícula ni números en cada
/// barra (se ve el máximo y las fechas de los extremos); el valor exacto sale al pasar el cursor o mantener
/// pulsado, y la tabla de "Detalle" más abajo es la alternativa para quien no pueda leer la gráfica.
class GraficaIngresos extends StatelessWidget {
  const GraficaIngresos({super.key, required this.periodos, required this.agrupacion});

  final List<Periodo> periodos;
  final Agrupacion agrupacion;

  static const _alto = 140.0;

  String _etiqueta(Periodo p) => switch (agrupacion) {
    Agrupacion.dia => formatearDiaCorto(p.desde),
    Agrupacion.semana => '${formatearDiaCorto(p.desde)} – ${formatearDiaCorto(p.hasta)}',
    Agrupacion.mes => formatearMes(p.desde),
  };

  String _mensaje(Periodo p) {
    final n = p.servicios;
    final detalle = p.servicios == 0 ? 'sin servicios' : '$n ${n == 1 ? 'servicio' : 'servicios'} · ${formatearPesos(p.centavos)}';
    return '${_etiqueta(p)}: $detalle';
  }

  @override
  Widget build(BuildContext context) {
    final color = colorBarra(context);
    final maximo = periodos.fold<int>(0, (m, p) => p.centavos > m ? p.centavos : m);
    final estiloMeta = context.metaStyle;
    final gris = Theme.of(context).dividerColor;

    return Semantics(
      label: 'Gráfica de ingresos por ${agrupacion.etiqueta}. '
          'Total ${formatearPesos(periodos.fold(0, (s, p) => s + p.centavos))}. '
          'El detalle está en la tabla de abajo.',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(maximo == 0 ? 'Sin ingresos en el rango' : 'Máximo ${formatearPesos(maximo)} por ${agrupacion.etiqueta}', style: estiloMeta),
            const SizedBox(height: 8),
            SizedBox(
              height: _alto,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < periodos.length; i++)
                    Expanded(
                      child: Padding(
                        // 2 px de hueco a cada lado = 1 px entre barras vecinas más el que da el redondeo.
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Tooltip(
                          message: _mensaje(periodos[i]),
                          triggerMode: TooltipTriggerMode.tap,
                          child: Container(
                            key: ValueKey('barra-$i'),
                            // La zona tocable es toda la columna; la barra visible es solo lo que mide su valor.
                            alignment: Alignment.bottomCenter,
                            color: Colors.transparent,
                            child: FractionallySizedBox(
                              heightFactor: maximo == 0 || periodos[i].centavos == 0
                                  ? 0
                                  : (periodos[i].centavos / maximo).clamp(0.02, 1.0),
                              widthFactor: 1,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: color,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // La base: una línea suave, no una cuadrícula.
            Divider(height: 1, thickness: 1, color: gris),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_etiqueta(periodos.first), style: estiloMeta),
                if (periodos.length > 1) Text(_etiqueta(periodos.last), style: estiloMeta),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Una barra horizontal delgada que muestra qué parte del total es [valor] (para los desgloses).
class BarraProporcion extends StatelessWidget {
  const BarraProporcion({super.key, required this.valor, required this.maximo});

  final int valor;
  final int maximo;

  @override
  Widget build(BuildContext context) {
    final f = maximo <= 0 ? 0.0 : (valor / maximo).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: colorBarra(context).withValues(alpha: Tokens.fillAlpha))),
            FractionallySizedBox(
              widthFactor: valor > 0 ? f.clamp(0.02, 1.0) : 0,
              child: ColoredBox(color: colorBarra(context)),
            ),
          ],
        ),
      ),
    );
  }
}
