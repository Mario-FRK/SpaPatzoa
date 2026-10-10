import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fechas.dart';
import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../agenda/modelos_reserva.dart';
import '../agenda/reserva_detalle.dart';
import '../agenda/reservas_repository.dart' show reservasProvider;
import '../auth/auth_repository.dart';
import '../cabinas/cabinas.dart';
import '../clientes/clientes.dart';
import '../pagos/movimientos.dart';
import '../pagos/seccion_pago.dart' show iconoPago;
import 'tablero.dart';

/// Periodo del "top de servicios".
enum PeriodoTop {
  hoy('Hoy'),
  semana('Semana'),
  mes('Mes');

  const PeriodoTop(this.etiqueta);
  final String etiqueta;
}

/// Inicio: el tablero del día. Lo que está pasando AHORA (cabinas, cola), lo que requiere
/// atención (reservas sin masajista, dinero por cobrar) y cómo va el negocio (top de servicios).
/// Se actualiza solo cada medio minuto para que "ahora" sea de verdad ahora.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late DateTime _ahora;
  Timer? _reloj;
  PeriodoTop _periodo = PeriodoTop.mes;

  @override
  void initState() {
    super.initState();
    _ahora = ref.read(relojProvider)();
    // El temporizador vive aquí (y se cancela al salir) en vez de en un proveedor: así no queda
    // un temporizador huérfano cuando la pantalla se cierra.
    _reloj = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _ahora = ref.read(relojProvider)());
    });
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  (DateTime, DateTime) _rango(PeriodoTop p) {
    final hoy = inicioDelDia(_ahora);
    return switch (p) {
      PeriodoTop.hoy => (hoy, DateTime(hoy.year, hoy.month, hoy.day + 1)),
      PeriodoTop.semana => (inicioDeSemana(hoy), DateTime(hoy.year, hoy.month, inicioDeSemana(hoy).day + 7)),
      PeriodoTop.mes => (DateTime(hoy.year, hoy.month, 1), DateTime(hoy.year, hoy.month + 1, 1)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final perfil = ref.watch(sesionProvider);
    final esAdmin = perfil?.esAdministrador ?? false;
    final reservas = ref.watch(reservasProvider).value ?? const <Reserva>[];
    final cabinas = [for (final c in ref.watch(cabinasProvider).value ?? const <Cabina>[]) if (c.activa) c];
    final clientes = ref.watch(clientesProvider).value ?? const <Cliente>[];
    final movimientos = ref.watch(movimientosProvider).value ?? const <Movimiento>[];
    final pagos = ref.watch(estadoPagoPorReservaProvider);
    final nombres = {for (final c in clientes) c.id: c.nombre};

    final dia = inicioDelDia(_ahora);
    final resumen = resumenDelDia(dia: dia, reservas: reservas, movimientos: movimientos, cabinasActivas: cabinas.length);
    final espacios = infoEspacios(ahora: _ahora, cabinas: cabinas, reservas: reservas, nombresClientes: nombres);
    final cola = colaDelDia(_ahora, reservas);
    final (desde, hasta) = _rango(_periodo);
    final top = topServicios(reservas, desde: desde, hasta: hasta);
    final cumples = cumpleanosDe(dia, clientes);
    final cabinasLibres = espacios.where((e) => !e.esTemazcal && e.estado == EstadoEspacio.libre).length;

    return LayoutBuilder(
      builder: (context, c) {
        final ancho = c.maxWidth >= 860;
        final colaW = _Cola(items: cola, nombres: nombres, pagos: pagos, ahora: _ahora);
        final lateral = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Seccion(
              titulo: 'Cabinas ahora',
              icono: Icons.meeting_room_outlined,
              hijo: _CabinasAhora(espacios: espacios),
            ),
            const SizedBox(height: 16),
            _Seccion(
              titulo: 'Servicios más pedidos',
              icono: Icons.leaderboard_outlined,
              acciones: Wrap(
                spacing: 6,
                children: [
                  for (final p in PeriodoTop.values)
                    ChoiceChip(
                      label: Text(p.etiqueta),
                      selected: _periodo == p,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _periodo = p),
                    ),
                ],
              ),
              hijo: _Top(items: top, periodo: _periodo),
            ),
            if (cumples.isNotEmpty) ...[
              const SizedBox(height: 16),
              _Seccion(
                titulo: 'Cumpleaños de hoy',
                icono: Icons.cake_outlined,
                hijo: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final cl in cumples)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text('${cl.nombre}${cl.aceptaMensajes ? ' · acepta mensajes' : ''}'),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _Encabezado(nombre: perfil?.nombre ?? '', rol: perfil?.rol.etiqueta ?? '', ahora: _ahora),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _Kpi(
                  icono: Icons.event_note_outlined,
                  valor: '${resumen.reservas}',
                  etiqueta: 'Reservas hoy',
                  detalle: '${resumen.atendidas} atendida${resumen.atendidas == 1 ? '' : 's'}',
                  alTocar: () => context.go('/agenda'),
                ),
                _Kpi(
                  icono: Icons.spa_outlined,
                  valor: '${resumen.enServicio}',
                  etiqueta: 'En servicio',
                  detalle: '${resumen.esperando} esperando',
                  alTocar: () => context.go('/agenda'),
                ),
                _Kpi(
                  icono: Icons.meeting_room_outlined,
                  valor: '$cabinasLibres de ${cabinas.length}',
                  etiqueta: 'Cabinas libres',
                  detalle: 'Ocupación del día ${(resumen.ocupacion * 100).round()}%',
                  alTocar: () => context.go('/cabinas'),
                ),
                _Kpi(
                  icono: Icons.person_search_outlined,
                  valor: '${resumen.sinMasajista}',
                  etiqueta: 'Sin masajista',
                  detalle: resumen.sinMasajista == 0 ? 'Todas asignadas' : 'Falta asignar',
                  alerta: resumen.sinMasajista > 0,
                  alTocar: () => context.go('/agenda'),
                ),
                _Kpi(
                  icono: Icons.payments_outlined,
                  valor: '${resumen.conSaldo}',
                  etiqueta: 'Con saldo pendiente',
                  // El monto es del administrador; recepción ve cuántas reservas faltan por cobrar.
                  detalle: esAdmin && resumen.conSaldo > 0 ? formatearPesos(resumen.saldoCentavos) : 'reservas de hoy',
                  alerta: resumen.conSaldo > 0,
                  alTocar: () => context.go('/agenda'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (ancho)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: _Seccion(titulo: 'Cola de hoy', icono: Icons.queue_outlined, hijo: colaW)),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: lateral),
                ],
              )
            else ...[
              _Seccion(titulo: 'Cola de hoy', icono: Icons.queue_outlined, hijo: colaW),
              const SizedBox(height: 16),
              lateral,
            ],
          ],
        );
      },
    );
  }
}

class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.nombre, required this.rol, required this.ahora});
  final String nombre;
  final String rol;
  final DateTime ahora;

  @override
  Widget build(BuildContext context) {
    final fecha = formatearFechaLarga(ahora);
    return Row(
      children: [
        Image.asset('assets/logo_recortado.png', height: 64, semanticLabel: 'Logotipo de Patzoa'),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hola, $nombre', style: context.sectionTitle),
              Text('${fecha[0].toUpperCase()}${fecha.substring(1)} · ${horaLocal(ahora)}', style: context.metaStyle),
              Text(rol, style: context.metaStyle),
            ],
          ),
        ),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.icono,
    required this.valor,
    required this.etiqueta,
    required this.detalle,
    required this.alTocar,
    this.alerta = false,
  });

  final IconData icono;
  final String valor;
  final String etiqueta;
  final String detalle;
  final VoidCallback alTocar;

  /// Pide atención. Se marca con ícono y texto además del color, nunca solo con el color.
  final bool alerta;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: AppCard(
        onTap: alTocar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icono, size: 18, color: alerta ? Tokens.semanticAmber : null),
                const SizedBox(width: 6),
                Expanded(child: Text(etiqueta, style: context.metaStyle, overflow: TextOverflow.ellipsis)),
                if (alerta) const Icon(Icons.priority_high, size: 16, color: Tokens.semanticAmber),
              ],
            ),
            const SizedBox(height: 6),
            Text(valor, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            Text(detalle, style: context.metaStyle.copyWith(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

/// Marco de cada bloque del tablero.
class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.icono, required this.hijo, this.acciones});
  final String titulo;
  final IconData icono;
  final Widget hijo;
  final Widget? acciones;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Título y botones en una línea si caben; si la columna es angosta (tablet, teléfono), los botones bajan.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icono, size: 20),
                  const SizedBox(width: 8),
                  Flexible(child: Text(titulo, style: context.sectionTitle)),
                ],
              ),
              ?acciones,
            ],
          ),
          const SizedBox(height: 12),
          hijo,
        ],
      ),
    );
  }
}

class _Cola extends StatelessWidget {
  const _Cola({required this.items, required this.nombres, required this.pagos, required this.ahora});
  final List<ItemCola> items;
  final Map<String, String> nombres;
  final Map<String, EstadoPago> pagos;
  final DateTime ahora;

  static const _maximo = 14;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text('Nadie en la cola: no hay reservas pendientes hoy.', style: context.metaStyle),
      );
    }
    final visibles = items.take(_maximo).toList();
    final hidden = items.length - visibles.length;
    final children = <Widget>[];
    FaseCola? faseActual;
    for (final it in visibles) {
      if (it.fase != faseActual) {
        faseActual = it.fase;
        final n = items.where((x) => x.fase == it.fase).length;
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text('${it.fase.etiqueta} ($n)', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        );
      }
      children.add(_FilaCola(item: it, cliente: nombres[it.reserva.clienteId] ?? 'Cliente', pago: pagos[it.reserva.id]));
    }
    if (hidden > 0) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Y $hidden más: míralas en la agenda.', style: context.metaStyle),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

class _FilaCola extends StatelessWidget {
  const _FilaCola({required this.item, required this.cliente, required this.pago});
  final ItemCola item;
  final String cliente;
  final EstadoPago? pago;

  @override
  Widget build(BuildContext context) {
    final p = item.partida;
    final cuando = switch (item.fase) {
      FaseCola.porLlegar when item.retrasada => 'Retrasada ${etiquetaDuracion(-item.minutos)}',
      FaseCola.porLlegar when item.minutos < 60 => 'En ${item.minutos} min',
      _ => null,
    };
    final cobro = pago;
    final conCobro = cobro != null && cobro != EstadoPago.sinPago;
    return InkWell(
      borderRadius: BorderRadius.circular(Tokens.radius),
      onTap: () => verReserva(context, item.reserva.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            SizedBox(width: 52, child: Text(horaLocal(p.inicio), style: const TextStyle(fontWeight: FontWeight.w800))),
            Icon(iconoEstado(item.reserva.estado), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p.servicioNombre}${p.personas > 1 ? ' (${p.personas} personas)' : ''}${item.masServicios > 0 ? ' + ${item.masServicios} más' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(cliente, style: context.metaStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (cuando != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  cuando,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: item.retrasada ? Tokens.semanticAmber : null),
                ),
              ),
            if (conCobro) ...[Icon(iconoPago(cobro), size: 14), const SizedBox(width: 3), Text(cobro.etiqueta, style: context.metaStyle.copyWith(fontSize: 11))],
          ],
        ),
      ),
    );
  }
}

class _CabinasAhora extends StatelessWidget {
  const _CabinasAhora({required this.espacios});
  final List<InfoEspacio> espacios;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final e in espacios)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  e.esTemazcal ? Icons.local_fire_department_outlined : Icons.meeting_room_outlined,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(_detalle(e), style: context.metaStyle.copyWith(fontSize: 12)),
                    ],
                  ),
                ),
                Chip(
                  label: Text(e.estado.etiqueta, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    switch (e.estado) {
                      EstadoEspacio.libre => Icons.check_circle_outline,
                      EstadoEspacio.ocupado => Icons.person,
                      EstadoEspacio.limpieza => Icons.cleaning_services_outlined,
                    },
                    size: 14,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _detalle(InfoEspacio e) {
    switch (e.estado) {
      case EstadoEspacio.ocupado:
        return 'Hasta las ${horaLocal(e.hasta!)} · ${e.detalle ?? ''}';
      case EstadoEspacio.limpieza:
        return 'Lista a las ${horaLocal(e.hasta!)}';
      case EstadoEspacio.libre:
        return e.siguiente == null ? 'Sin más reservas hoy' : 'Siguiente reserva a las ${horaLocal(e.siguiente!)}';
    }
  }
}

class _Top extends StatelessWidget {
  const _Top({required this.items, required this.periodo});
  final List<TopServicio> items;
  final PeriodoTop periodo;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text('Sin reservas ${periodo == PeriodoTop.hoy ? 'hoy' : (periodo == PeriodoTop.semana ? 'esta semana' : 'este mes')}.', style: context.metaStyle),
      );
    }
    final maximo = items.first.reservas;
    return Column(
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(width: 22, child: Text('${i + 1}.', style: context.metaStyle)),
                    Expanded(child: Text(items[i].nombre, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Text(
                      '${items[i].reservas} reserva${items[i].reservas == 1 ? '' : 's'}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 22, top: 3),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: items[i].reservas / maximo,
                      minHeight: 6,
                      backgroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
                      valueColor: const AlwaysStoppedAnimation(Tokens.accent),
                    ),
                  ),
                ),
                if (items[i].personas != items[i].reservas)
                  Padding(
                    padding: const EdgeInsets.only(left: 22, top: 2),
                    child: Text('${items[i].personas} personas', style: context.metaStyle.copyWith(fontSize: 11)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
