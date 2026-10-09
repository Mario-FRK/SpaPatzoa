import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fechas.dart';
import '../../core/theme/app_theme.dart';
import '../cabinas/cabinas.dart';
import '../clientes/clientes.dart';
import '../masajistas/personal.dart';
import '../pagos/movimientos.dart';
import '../pagos/seccion_pago.dart' show iconoPago;
import '../servicios/modelos_servicio.dart';
import 'agenda_comun.dart';
import 'agenda_mes.dart';
import 'agenda_semana.dart';
import 'modelos_reserva.dart';
import 'motor_reservas.dart';
import 'reserva_detalle.dart';
import 'reserva_dialogo.dart';
import 'reservas_repository.dart';
import 'sesion_temazcal.dart';

/// Escala de la línea de tiempo: píxeles por minuto. 1.5 deja un servicio de 30 min con 45 px,
/// suficiente para leer el nombre, y el día completo cabe en unas dos pantallas.
const _ppm = 1.5;

/// La línea de tiempo muestra una hora más después del cierre para que se vea la limpieza de lo último.
const _finVistaMin = Horario.cierreMin + 60;
const _anchoGutter = 52.0;
const _altoEncabezado = 44.0;
const _anchoMinColumna = 150.0;

double _y(int minutoDelDia) => (minutoDelDia - Horario.aperturaMin) * _ppm;

class _Col {
  const _Col(this.id, this.titulo, {this.temazcal = false});
  final String id;
  final String titulo;
  final bool temazcal;
}

/// Agenda del spa en tres vistas:
///  - Día: una columna por cabina y una para el temazcal, con cada reserva a su altura real y
///    la limpieza como una franja más clara debajo.
///  - Semana: una columna por día, con las reservas de todas las cabinas juntas.
///  - Mes: un calendario con cuántas reservas y qué tan llenas están las cabinas cada día.
class AgendaPage extends ConsumerStatefulWidget {
  const AgendaPage({super.key});

  @override
  ConsumerState<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends ConsumerState<AgendaPage> {
  /// Día de referencia: el que se ve en la vista de día, y el que "contiene" la semana o el mes visibles.
  late DateTime _dia;
  VistaAgenda _vista = VistaAgenda.dia;

  @override
  void initState() {
    super.initState();
    _dia = inicioDelDia(ref.read(ahoraProvider));
  }

  /// Avanza o retrocede una unidad de la vista actual: un día, una semana o un mes.
  void _mover(int sentido) => setState(() {
    _dia = switch (_vista) {
      VistaAgenda.dia => DateTime(_dia.year, _dia.month, _dia.day + sentido),
      VistaAgenda.semana => DateTime(_dia.year, _dia.month, _dia.day + 7 * sentido),
      VistaAgenda.mes => _mismoDiaDeOtroMes(sentido),
    };
  });

  /// El mismo número de día en el mes anterior o siguiente; si no existe (31 → febrero), el último.
  DateTime _mismoDiaDeOtroMes(int sentido) {
    final ultimo = DateTime(_dia.year, _dia.month + sentido + 1, 0).day;
    return DateTime(_dia.year, _dia.month + sentido, _dia.day > ultimo ? ultimo : _dia.day);
  }

  String get _titulo => switch (_vista) {
    VistaAgenda.dia => formatearFechaLarga(_dia),
    VistaAgenda.semana => formatearSemana(inicioDeSemana(_dia)),
    VistaAgenda.mes => () {
      final m = formatearMes(_dia);
      return '${m[0].toUpperCase()}${m.substring(1)}';
    }(),
  };

  /// [desde, hasta): el tramo de calendario que cubre la vista actual.
  (DateTime, DateTime) get _rango => switch (_vista) {
    VistaAgenda.dia => (_dia, DateTime(_dia.year, _dia.month, _dia.day + 1)),
    VistaAgenda.semana => (inicioDeSemana(_dia), DateTime(_dia.year, _dia.month, inicioDeSemana(_dia).day + 7)),
    VistaAgenda.mes => (DateTime(_dia.year, _dia.month, 1), DateTime(_dia.year, _dia.month + 1, 1)),
  };

  Future<void> _elegirDia() async {
    final ahora = ref.read(ahoraProvider);
    final f = await showDatePicker(
      context: context,
      initialDate: _dia,
      firstDate: DateTime(ahora.year - 2),
      lastDate: DateTime(ahora.year + 2),
    );
    if (f != null) setState(() => _dia = inicioDelDia(f));
  }

  /// Desde la semana o el mes, tocar un día lleva a su vista de día.
  void _irADia(DateTime d) => setState(() {
    _dia = inicioDelDia(d);
    _vista = VistaAgenda.dia;
  });

  Future<void> _nueva({int? minuto, String? cabinaId, DateTime? dia}) =>
      pedirReserva(context, dia: dia ?? _dia, minutoInicial: minuto, cabinaId: cabinaId);

  /// Una sesión grupal (temazcal comunitario) se abre como sesión, para agregar o quitar gente;
  /// cualquier otra reserva, directo a su detalle.
  Future<void> _abrir(PiezaAgenda item) {
    final p = item.partida;
    if (item.esSesion) {
      return verSesionTemazcal(context, servicioId: p.servicioId, inicio: p.inicio);
    }
    return verReserva(context, item.reservas.single.id);
  }

  @override
  Widget build(BuildContext context) {
    final reservasAsync = ref.watch(reservasProvider);
    final ahora = ref.watch(ahoraProvider);
    final cabinas = [for (final c in ref.watch(cabinasProvider).value ?? const <Cabina>[]) if (c.activa) c];
    final clientes = {for (final c in ref.watch(clientesProvider).value ?? const <Cliente>[]) c.id: c};
    final personal = {for (final p in ref.watch(personalProvider).value ?? const <Personal>[]) p.id: p};
    final pagos = ref.watch(estadoPagoPorReservaProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _nueva(),
        icon: const Icon(Icons.add),
        label: const Text('Nueva reserva'),
      ),
      body: reservasAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('No se pudo cargar la agenda: $e')),
        data: (todas) {
          final (desde, hasta) = _rango;
          final enRango = [
            for (final r in todas)
              if (r.estado.ocupa)
                for (final p in r.partidas)
                  if (!p.inicio.isBefore(desde) && p.inicio.isBefore(hasta)) (r, p),
          ];
          final sinMasajista = enRango.where((x) => x.$2.personalIds.length < x.$2.terapeutasMin).map((x) => x.$1.id).toSet().length;
          final nReservas = enRango.map((x) => x.$1.id).toSet().length;
          final periodo = switch (_vista) {
            VistaAgenda.dia => 'este día',
            VistaAgenda.semana => 'esta semana',
            VistaAgenda.mes => 'este mes',
          };

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Cabecera(
                vista: _vista,
                titulo: _titulo,
                alVista: (v) => setState(() => _vista = v),
                alAnterior: () => _mover(-1),
                alSiguiente: () => _mover(1),
                alHoy: () => setState(() => _dia = inicioDelDia(ahora)),
                alElegir: _elegirDia,
                resumen: nReservas == 0
                    ? 'Sin reservas $periodo.${_vista == VistaAgenda.dia ? ' Toca un horario para agregar una.' : ''}'
                    : '$nReservas reserva${nReservas == 1 ? '' : 's'}${_vista == VistaAgenda.mes ? ' en el mes' : (_vista == VistaAgenda.semana ? ' en la semana' : '')}'
                        '${sinMasajista > 0 ? ' · $sinMasajista sin masajista asignada' : ''}',
                cerrado: _vista == VistaAgenda.dia && !Horario.diasAbiertos.contains(_dia.weekday),
              ),
              Expanded(
                child: switch (_vista) {
                  VistaAgenda.dia => _cuerpoDia(enRango, cabinas, clientes, personal, pagos),
                  VistaAgenda.semana => VistaSemana(
                    lunes: inicioDeSemana(_dia),
                    reservas: todas,
                    clientes: clientes,
                    hoy: ahora,
                    alAbrirDia: _irADia,
                    alAbrir: _abrir,
                    alTocarHueco: (dia, min) => _nueva(dia: dia, minuto: min),
                  ),
                  VistaAgenda.mes => VistaMes(
                    mes: _dia,
                    resumenes: resumirPorDia(todas),
                    cabinasActivas: cabinas.length,
                    hoy: ahora,
                    alAbrirDia: _irADia,
                  ),
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _cuerpoDia(
    List<(Reserva, Partida)> delDia,
    List<Cabina> cabinas,
    Map<String, Cliente> clientes,
    Map<String, Personal> personal,
    Map<String, EstadoPago> pagos,
  ) {
    final columnas = [for (final c in cabinas) _Col(c.id, c.nombre), const _Col('temazcal', 'Temazcal', temazcal: true)];
    return LayoutBuilder(
      builder: (context, c) {
        final colW = ((c.maxWidth - _anchoGutter) / columnas.length).clamp(_anchoMinColumna, double.infinity);
        final total = _anchoGutter + colW * columnas.length;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: total,
            height: c.maxHeight,
            child: Column(
              children: [
                _Encabezados(columnas: columnas, colW: colW),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 10, bottom: 96),
                    child: SizedBox(
                      height: (_finVistaMin - Horario.aperturaMin) * _ppm,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _Horas(),
                          for (final col in columnas)
                            SizedBox(
                              width: colW,
                              child: _ColumnaDia(
                                col: col,
                                items: _itemsDe(col, delDia),
                                clientes: clientes,
                                personal: personal,
                                pagos: pagos,
                                cabinas: {for (final cb in cabinas) cb.id: cb.nombre},
                                alTocarHueco: (min) => _nueva(minuto: min, cabinaId: col.temazcal ? null : col.id),
                                alAbrir: _abrir,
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

  /// Piezas de una columna. En el temazcal, las reservas de una sesión grupal (mismo servicio,
  /// misma hora) se juntan en una sola pieza; cada una sigue siendo una reserva aparte.
  List<PiezaAgenda> _itemsDe(_Col col, List<(Reserva, Partida)> delDia) => agruparPiezas([
    for (final (r, p) in delDia)
      if (col.temazcal ? p.lugar == Lugar.temazcal : p.cabinaIds.contains(col.id)) (r, p),
  ]);
}

class _Cabecera extends StatelessWidget {
  const _Cabecera({
    required this.vista,
    required this.titulo,
    required this.alVista,
    required this.alAnterior,
    required this.alSiguiente,
    required this.alHoy,
    required this.alElegir,
    required this.resumen,
    required this.cerrado,
  });

  final VistaAgenda vista;
  final String titulo;
  final void Function(VistaAgenda) alVista;
  final VoidCallback alAnterior;
  final VoidCallback alSiguiente;
  final VoidCallback alHoy;
  final VoidCallback alElegir;
  final String resumen;
  final bool cerrado;

  @override
  Widget build(BuildContext context) {
    final unidad = vista.etiqueta; // "Día", "Semana" o "Mes"
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(tooltip: '$unidad anterior', icon: const Icon(Icons.chevron_left), onPressed: alAnterior),
              OutlinedButton(onPressed: alHoy, child: const Text('Hoy')),
              IconButton(tooltip: '$unidad siguiente', icon: const Icon(Icons.chevron_right), onPressed: alSiguiente),
              TextButton.icon(
                onPressed: alElegir,
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(titulo, style: context.sectionTitle),
              ),
              if (cerrado) const Chip(avatar: Icon(Icons.lock_outline, size: 16), label: Text('Cerrado los domingos')),
              const SizedBox(width: 8),
              SegmentedButton<VistaAgenda>(
                showSelectedIcon: false,
                segments: [
                  for (final v in VistaAgenda.values) ButtonSegment(value: v, icon: Icon(v.icono, size: 18), label: Text(v.etiqueta)),
                ],
                selected: {vista},
                onSelectionChanged: (s) => alVista(s.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: Tokens.accent.withValues(alpha: 0.3),
                  selectedForegroundColor: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          Padding(padding: const EdgeInsets.only(left: 8), child: Text(resumen, style: context.metaStyle)),
        ],
      ),
    );
  }
}

class _Encabezados extends StatelessWidget {
  const _Encabezados({required this.columnas, required this.colW});
  final List<_Col> columnas;
  final double colW;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _altoEncabezado,
      child: Row(
        children: [
          const SizedBox(width: _anchoGutter),
          for (final c in columnas)
            SizedBox(
              width: colW,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Tokens.accent.withValues(alpha: Tokens.fillAlpha),
                    borderRadius: BorderRadius.circular(Tokens.radius),
                    border: Border.all(color: Tokens.accent.withValues(alpha: Tokens.borderAlpha)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(c.temazcal ? Icons.local_fire_department_outlined : Icons.meeting_room_outlined, size: 18),
                      const SizedBox(width: 6),
                      Flexible(child: Text(c.titulo, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Columna de horas a la izquierda.
class _Horas extends StatelessWidget {
  const _Horas();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _anchoGutter,
      child: Stack(
        children: [
          for (var m = Horario.aperturaMin; m <= _finVistaMin; m += 60)
            Positioned(
              top: _y(m) - 8,
              left: 0,
              right: 8,
              child: Text(formatearHora(m), textAlign: TextAlign.right, style: context.metaStyle),
            ),
        ],
      ),
    );
  }
}

class _ColumnaDia extends StatelessWidget {
  const _ColumnaDia({
    required this.col,
    required this.items,
    required this.clientes,
    required this.personal,
    required this.pagos,
    required this.cabinas,
    required this.alTocarHueco,
    required this.alAbrir,
  });

  final _Col col;
  final List<PiezaAgenda> items;
  final Map<String, Cliente> clientes;
  final Map<String, Personal> personal;
  final Map<String, EstadoPago> pagos;
  final Map<String, String> cabinas;
  final void Function(int minuto) alTocarHueco;
  final void Function(PiezaAgenda item) alAbrir;

  @override
  Widget build(BuildContext context) {
    final linea = Theme.of(context).colorScheme.outline;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Tocar un hueco vacío abre una reserva nueva a esa hora, redondeada a 15 minutos.
      onTapUp: (d) {
        final minuto = Horario.aperturaMin + (d.localPosition.dy / _ppm / 15).round() * 15;
        alTocarHueco(minuto.clamp(Horario.aperturaMin, Horario.cierreMin));
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(border: Border.symmetric(vertical: BorderSide(color: linea.withValues(alpha: 0.25)))),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Después del cierre: sombreado, para ver de un vistazo qué cae fuera de horario.
            Positioned(
              top: _y(Horario.cierreMin),
              left: 0,
              right: 0,
              bottom: 0,
              child: ColoredBox(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05)),
            ),
            for (var m = Horario.aperturaMin; m <= _finVistaMin; m += 30)
              Positioned(
                top: _y(m),
                left: 0,
                right: 0,
                height: 1,
                child: ColoredBox(color: linea.withValues(alpha: m % 60 == 0 ? 0.35 : 0.15)),
              ),
            for (final i in items) ..._pieza(context, i),
          ],
        ),
      ),
    );
  }

  List<Widget> _pieza(BuildContext context, PiezaAgenda item) {
    final p = item.partida;
    final top = _y(Horario.minutosDelDia(p.inicio));
    final alto = (p.duracionMin * _ppm).clamp(30.0, double.infinity);
    final r = item.reservas.first;
    final esGrupo = col.temazcal && p.grupal;
    final personasGrupo = item.personas;

    final titulo = esGrupo
        ? '${p.servicioNombre} · $personasGrupo/${p.capacidad}'
        : p.servicioNombre;
    final cliente = esGrupo
        ? '${item.reservas.length} reserva${item.reservas.length == 1 ? '' : 's'}'
        : (clientes[r.clienteId]?.nombre ?? 'Cliente');
    final otras = [for (final id in p.cabinaIds) if (id != col.id) cabinas[id] ?? 'Cabina'];
    // Una visita con varios servicios seguidos: cada bloque dice cuál es ("1 de 2").
    final orden = [...r.partidas]..sort((a, b) => a.inicio.compareTo(b.inicio));
    final marcaVisita = esGrupo || orden.length < 2 ? '' : ' · ${orden.indexWhere((x) => x.id == p.id) + 1} de ${orden.length}';
    final equipo = [for (final id in p.personalIds) personal[id]?.nombre.split(' ').first ?? ''];
    final faltan = p.terapeutasMin - p.personalIds.length;
    // El cobro es por reserva; en una sesión grupal hay varias, así que ahí no se resume en un solo estado.
    final pago = esGrupo ? null : pagos[r.id];

    return [
      Positioned(
        top: top,
        left: 2,
        right: 2,
        height: alto,
        child: _Bloque(
          estado: r.estado,
          titulo: titulo,
          cliente: '${otras.isEmpty ? cliente : '$cliente · con ${otras.join(', ')}'}$marcaVisita',
          horas: '${horaLocal(p.inicio)}–${horaLocal(p.fin)}',
          equipo: equipo,
          faltan: faltan,
          pago: pago,
          alto: alto,
          tooltip: '$titulo\n$cliente$marcaVisita\n${horaLocal(p.inicio)} a ${horaLocal(p.fin)} · ${r.estado.etiqueta}${pago == null ? '' : ' · ${pago.etiqueta}'}',
          alTocar: () => alAbrir(item),
        ),
      ),
      // La limpieza: la cabina sigue ocupada, pero ya no hay cliente en ella.
      if (p.limpiezaMin > 0)
        Positioned(
          top: top + (p.duracionMin * _ppm).clamp(30.0, double.infinity),
          left: 2,
          right: 2,
          height: p.limpiezaMin * _ppm,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.07),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(6)),
              ),
              child: Center(child: Text('limpieza', style: context.metaStyle.copyWith(fontSize: 9))),
            ),
          ),
        ),
    ];
  }
}

class _Bloque extends StatelessWidget {
  const _Bloque({
    required this.estado,
    required this.titulo,
    required this.cliente,
    required this.horas,
    required this.equipo,
    required this.faltan,
    this.pago,
    required this.alto,
    required this.tooltip,
    required this.alTocar,
  });

  final EstadoReserva estado;
  final String titulo;
  final String cliente;
  final String horas;
  final List<String> equipo;
  final int faltan;
  final EstadoPago? pago;
  final double alto;
  final String tooltip;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Más fuerte = más avanzado. Además del color, cada estado lleva su ícono y su nombre.
    final (fill, borde, texto) = switch (estado) {
      EstadoReserva.programada => (Tokens.accent.withValues(alpha: 0.10), Tokens.accent.withValues(alpha: 0.5), scheme.onSurface),
      EstadoReserva.confirmada => (Tokens.accent.withValues(alpha: 0.25), Tokens.accent.withValues(alpha: 0.7), scheme.onSurface),
      EstadoReserva.llego => (Tokens.accent.withValues(alpha: 0.45), Tokens.accent, scheme.onSurface),
      EstadoReserva.enServicio => (Tokens.accent, Tokens.accent, Tokens.onAccent),
      _ => (scheme.onSurfaceVariant.withValues(alpha: 0.14), scheme.onSurfaceVariant.withValues(alpha: 0.4), scheme.onSurfaceVariant),
    };
    final detalle = TextStyle(fontSize: 11, color: texto);
    final cobro = pago;
    // "Sin pago" es lo normal y no se marca; solo se destaca lo que ya tiene dinero recibido.
    final cobroVisible = cobro != null && cobro != EstadoPago.sinPago;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: borde)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: ClipRect(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(iconoEstado(estado), size: 13, color: texto),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: texto)),
                      ),
                      if (cobroVisible) Icon(iconoPago(cobro), size: 12, color: texto),
                    ],
                  ),
                  Text(cliente, maxLines: 1, overflow: TextOverflow.ellipsis, style: detalle),
                  if (alto >= 62) Text('$horas · ${estado.etiqueta}${cobroVisible ? ' · ${cobro.etiqueta}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: detalle.copyWith(fontSize: 10)),
                  if (alto >= 80)
                    Row(
                      children: [
                        Icon(faltan > 0 ? Icons.person_add_alt : Icons.person_outline, size: 12, color: texto),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            [
                              if (equipo.isNotEmpty) equipo.join(' y '),
                              if (faltan > 0) 'Sin masajista${faltan > 1 && equipo.isEmpty ? 's' : ''}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: detalle.copyWith(fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
