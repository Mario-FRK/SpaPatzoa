import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fechas.dart';
import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../agenda/modelos_reserva.dart';
import '../agenda/reserva_detalle.dart' show verReserva;
import '../agenda/reservas_repository.dart' show reservasProvider;
import '../cabinas/cabinas.dart';
import '../clientes/clientes.dart';
import '../masajistas/personal.dart';
import '../pagos/movimientos.dart';
import '../servicios/servicios_repository.dart';
import 'grafica_ingresos.dart';
import 'reportes.dart';

/// Reportes (solo administrador). El rango de fechas es el filtro principal; después se puede
/// acotar por masajista, cabina o servicio. Solo cuenta lo ATENDIDO.
class ReportesPage extends ConsumerStatefulWidget {
  const ReportesPage({super.key});

  @override
  ConsumerState<ReportesPage> createState() => _ReportesPageState();
}

class _ReportesPageState extends ConsumerState<ReportesPage> {
  late final TextEditingController _desde;
  late final TextEditingController _hasta;
  String? _personalId;
  String? _cabinaId;
  String? _servicioId;

  @override
  void initState() {
    super.initState();
    final hoy = inicioDelDia(ref.read(ahoraProvider));
    // Por omisión, el mes en curso: lo más común al revisar cómo va el negocio.
    _desde = TextEditingController(text: formatearFecha(DateTime(hoy.year, hoy.month, 1)));
    _hasta = TextEditingController(text: formatearFecha(hoy));
  }

  @override
  void dispose() {
    _desde.dispose();
    _hasta.dispose();
    super.dispose();
  }

  void _rapido(DateTime desde, DateTime hasta) => setState(() {
    _desde.text = formatearFecha(desde);
    _hasta.text = formatearFecha(hasta);
  });

  @override
  Widget build(BuildContext context) {
    final hoy = inicioDelDia(ref.watch(ahoraProvider));
    final reservas = ref.watch(reservasProvider).value ?? const <Reserva>[];
    final movimientos = ref.watch(movimientosProvider).value ?? const <Movimiento>[];
    final cabinas = ref.watch(cabinasProvider).value ?? const <Cabina>[];
    final personal = ref.watch(personalProvider).value ?? const <Personal>[];
    final servicios = ref.watch(serviciosProvider).value ?? const [];
    final clientes = {for (final c in ref.watch(clientesProvider).value ?? const <Cliente>[]) c.id: c.nombre};

    final desde = leerFecha(_desde.text);
    final hasta = leerFecha(_hasta.text);
    final rangoValido = desde != null && hasta != null && !hasta.isBefore(desde);

    final resultado = !rangoValido
        ? null
        : armarReporte(
            reservas: reservas,
            movimientos: movimientos,
            filtro: FiltroReporte(
              desde: desde,
              hasta: hasta,
              personalId: _personalId,
              cabinaId: _cabinaId,
              servicioId: _servicioId,
            ),
            nombreCabina: (id) => cabinas.where((c) => c.id == id).firstOrNull?.nombre ?? 'Cabina',
            nombrePersonal: (id) => personal.where((p) => p.id == id).firstOrNull?.nombre ?? 'Masajista',
          );

    // Los desplegables incluyen a la gente/cabinas/servicios inactivos: tuvieron servicios en el pasado.
    DropdownMenuItem<String?> todos(String t) => DropdownMenuItem<String?>(value: null, child: Text(t));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Reportes', style: context.sectionTitle),
              const SizedBox(height: 4),
              const Text('Solo cuenta lo atendido. La fecha es la del servicio.'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ActionChip(label: const Text('Hoy'), onPressed: () => _rapido(hoy, hoy)),
                  ActionChip(
                    label: const Text('Esta semana'),
                    onPressed: () => _rapido(inicioDeSemana(hoy), hoy),
                  ),
                  ActionChip(
                    label: const Text('Este mes'),
                    onPressed: () => _rapido(DateTime(hoy.year, hoy.month, 1), hoy),
                  ),
                  ActionChip(
                    label: const Text('Mes pasado'),
                    onPressed: () => _rapido(DateTime(hoy.year, hoy.month - 1, 1), DateTime(hoy.year, hoy.month, 0)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, c) {
                  final fechas = [
                    AppDateField(
                      label: 'Desde',
                      controller: _desde,
                      onChanged: (_) => setState(() {}),
                      primeraFecha: DateTime(2020),
                      ultimaFecha: DateTime(hoy.year + 1, 12, 31),
                    ),
                    AppDateField(
                      label: 'Hasta',
                      controller: _hasta,
                      onChanged: (_) => setState(() {}),
                      primeraFecha: DateTime(2020),
                      ultimaFecha: DateTime(hoy.year + 1, 12, 31),
                    ),
                  ];
                  final filtros = [
                    AppDropdownField<String?>(
                      key: ValueKey('f-serv-$_servicioId'),
                      label: 'Servicio',
                      icon: Icons.spa_outlined,
                      value: _servicioId,
                      items: [
                        todos('Todos los servicios'),
                        for (final s in servicios) DropdownMenuItem<String?>(value: s.id, child: Text(s.nombre)),
                      ],
                      onChanged: (v) => setState(() => _servicioId = v),
                    ),
                    AppDropdownField<String?>(
                      key: ValueKey('f-pers-$_personalId'),
                      label: 'Masajista',
                      icon: Icons.person_outline,
                      value: _personalId,
                      items: [
                        todos('Todas las masajistas'),
                        for (final p in personal) DropdownMenuItem<String?>(value: p.id, child: Text(p.nombre)),
                      ],
                      onChanged: (v) => setState(() => _personalId = v),
                    ),
                    AppDropdownField<String?>(
                      key: ValueKey('f-cab-$_cabinaId'),
                      label: 'Cabina',
                      icon: Icons.meeting_room_outlined,
                      value: _cabinaId,
                      items: [
                        todos('Todas las cabinas'),
                        for (final cb in cabinas) DropdownMenuItem<String?>(value: cb.id, child: Text(cb.nombre)),
                      ],
                      onChanged: (v) => setState(() => _cabinaId = v),
                    ),
                  ];
                  final ancho = c.maxWidth >= 720;
                  Widget fila(List<Widget> ws) => ancho
                      ? Row(
                          children: [
                            for (var i = 0; i < ws.length; i++) ...[
                              if (i > 0) const SizedBox(width: 12),
                              Expanded(child: ws[i]),
                            ],
                          ],
                        )
                      : Column(
                          children: [
                            for (var i = 0; i < ws.length; i++) ...[if (i > 0) const SizedBox(height: 12), ws[i]],
                          ],
                        );
                  return Column(children: [fila(fechas), const SizedBox(height: 12), fila(filtros)]);
                },
              ),
              if (_personalId != null || _cabinaId != null || _servicioId != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _personalId = null;
                      _cabinaId = null;
                      _servicioId = null;
                    }),
                    icon: const Icon(Icons.filter_alt_off_outlined),
                    label: const Text('Quitar filtros'),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (resultado == null)
          const AppCard(child: Text('Revisa las fechas: escribe un rango válido (la fecha final no puede ser anterior).'))
        else ...[
          _Resumen(r: resultado),
          const SizedBox(height: 16),
          if (resultado.lineas.isEmpty)
            const AppCard(child: Text('No hay servicios atendidos en ese rango con esos filtros.'))
          else ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bar_chart_outlined, size: 20),
                      const SizedBox(width: 8),
                      Text('Ingresos por ${resultado.agrupacion.etiqueta}', style: context.sectionTitle),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GraficaIngresos(periodos: resultado.periodos, agrupacion: resultado.agrupacion),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _Desglose(titulo: 'Por servicio', icono: Icons.spa_outlined, filas: resultado.porServicio),
            const SizedBox(height: 16),
            _Desglose(titulo: 'Por masajista', icono: Icons.person_outline, filas: resultado.porPersonal),
            const SizedBox(height: 16),
            _Desglose(titulo: 'Por cabina', icono: Icons.meeting_room_outlined, filas: resultado.porCabina),
            const SizedBox(height: 16),
            _Detalle(r: resultado, clientes: clientes),
          ],
        ],
      ],
    );
  }
}

class _Resumen extends StatelessWidget {
  const _Resumen({required this.r});
  final ResultadoReporte r;

  @override
  Widget build(BuildContext context) {
    Widget kpi(String etiqueta, String valor) => AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta),
          const SizedBox(height: 4),
          Text(valor, style: Theme.of(context).textTheme.headlineSmall),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(width: 200, child: kpi('Servicios atendidos', '${r.servicios}')),
            SizedBox(width: 200, child: kpi('Visitas', '${r.visitas}')),
            SizedBox(width: 200, child: kpi('Total atendido', formatearPesos(r.totalCentavos))),
            if (r.cobradoCentavos != null) ...[
              SizedBox(width: 200, child: kpi('Cobrado', formatearPesos(r.cobradoCentavos!))),
              SizedBox(width: 200, child: kpi('Por cobrar', formatearPesos(r.porCobrarCentavos!))),
            ],
          ],
        ),
        if (r.cobradoCentavos == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Con filtro de servicio, masajista o cabina no se muestra lo cobrado: '
              'los cobros se registran por reserva completa, no por servicio.',
            ),
          ),
        if (r.lineas.any((l) => l.partida.precioCentavos == 0))
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Hay servicios "según valoración" sin precio: no suman al total.'),
          ),
      ],
    );
  }
}

class _Desglose extends StatelessWidget {
  const _Desglose({required this.titulo, required this.icono, required this.filas});
  final String titulo;
  final IconData icono;
  final List<Subtotal> filas;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icono, size: 20),
              const SizedBox(width: 8),
              Text(titulo, style: context.sectionTitle),
            ],
          ),
          const SizedBox(height: 8),
          for (final f in filas)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(f.nombre)),
                      Text('${f.servicios} ${f.servicios == 1 ? 'servicio' : 'servicios'}'),
                      const SizedBox(width: 16),
                      SizedBox(width: 90, child: Text(formatearPesos(f.centavos), textAlign: TextAlign.right)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  BarraProporcion(valor: f.centavos, maximo: filas.first.centavos),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Detalle extends StatelessWidget {
  const _Detalle({required this.r, required this.clientes});
  final ResultadoReporte r;
  final Map<String, String> clientes;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.list_alt_outlined, size: 20),
              const SizedBox(width: 8),
              Text('Detalle', style: context.sectionTitle),
            ],
          ),
          const SizedBox(height: 8),
          for (final l in r.lineas)
            ListTile(
              key: ValueKey('detalle-${l.partida.id}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(l.partida.servicioNombre),
              subtitle: Text('${formatearFecha(l.partida.inicio)} ${horaLocal(l.partida.inicio)} · ${clientes[l.reserva.clienteId] ?? 'Cliente'}'),
              trailing: Text(l.partida.precioCentavos == 0 ? 'Por valorar' : formatearPesos(l.partida.precioCentavos)),
              onTap: () => verReserva(context, l.reserva.id),
            ),
        ],
      ),
    );
  }
}
