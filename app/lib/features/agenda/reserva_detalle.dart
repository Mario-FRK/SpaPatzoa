import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fechas.dart';
import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../cabinas/cabinas.dart';
import '../clientes/clientes.dart';
import '../avisos/aviso_dialogo.dart';
import '../masajistas/personal.dart';
import '../pagos/seccion_pago.dart';
import '../servicios/imagenes.dart';
import '../servicios/modelos_servicio.dart';
import '../servicios/servicios_page.dart' show IconoCategoria;
import '../servicios/servicios_repository.dart';
import 'modelos_reserva.dart';
import 'reserva_dialogo.dart';
import 'reservas_repository.dart';

/// Ícono de cada estado. La interfaz nunca depende solo del color para decir en qué estado está algo.
IconData iconoEstado(EstadoReserva e) => switch (e) {
  EstadoReserva.programada => Icons.schedule,
  EstadoReserva.confirmada => Icons.event_available,
  EstadoReserva.llego => Icons.how_to_reg,
  EstadoReserva.enServicio => Icons.spa,
  EstadoReserva.atendida => Icons.check_circle_outline,
  EstadoReserva.cancelada => Icons.cancel_outlined,
  EstadoReserva.noAsistio => Icons.person_off_outlined,
};

/// Abre el detalle de una reserva. Se vuelve a leer de la lista cada vez, así lo que se
/// cambie (estado, masajista) se ve de inmediato sin cerrar y reabrir.
Future<void> verReserva(BuildContext context, String reservaId) {
  return showDialog<void>(context: context, builder: (_) => _ReservaDetalle(reservaId: reservaId));
}

void _avisoEn(BuildContext context, String mensaje) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));

/// Cambia el estado de una reserva. Si es cancelar, primero pide el motivo ([tituloMotivo] cambia
/// el texto cuando es "quitar de una sesión" en vez de cancelar una reserva completa).
Future<void> cambiarEstadoReserva(
  BuildContext context,
  WidgetRef ref,
  Reserva r,
  EstadoReserva nuevo, {
  String tituloMotivo = 'Cancelar reserva',
}) async {
  var motivo = '';
  if (nuevo == EstadoReserva.cancelada) {
    final m = await showDialog<String>(context: context, builder: (_) => _MotivoDialogo(titulo: tituloMotivo));
    if (m == null) return;
    motivo = m;
  }
  try {
    await ref.read(reservasProvider.notifier).cambiarEstado(r, nuevo, motivo: motivo);
  } on TransicionInvalida catch (e) {
    if (context.mounted) _avisoEn(context, e.toString());
  } on ReservaConConflicto catch (e) {
    if (context.mounted) _avisoEn(context, e.toString());
  }
}

/// Personas que OTRAS reservas ya tienen en la misma sesión grupal (mismo servicio y hora de inicio).
int ocupadosPorOtras(Iterable<Reserva> todas, Partida p, String reservaId) => todas
    .where((x) => x.id != reservaId && x.estado.ocupa)
    .expand((x) => x.partidas)
    .where((o) => o.grupal && o.servicioId == p.servicioId && o.inicio == p.inicio)
    .fold<int>(0, (a, o) => a + o.personas);

/// Cambia cuántas personas trae una reserva de una sesión grupal (agregar o quitar gente) y
/// recalcula su precio con el precio por persona de cuando se reservó.
Future<void> cambiarPersonasReserva(BuildContext context, WidgetRef ref, Reserva r, String partidaId, int nuevas) async {
  final p = r.partidas.firstWhere((x) => x.id == partidaId);
  final unitario = p.precioCentavos ~/ (p.personas < 1 ? 1 : p.personas);
  final nueva = r.copyWith(
    partidas: [for (final x in r.partidas) if (x.id == p.id) x.copyWith(personas: nuevas, precioCentavos: unitario * nuevas) else x],
  );
  try {
    await ref.read(reservasProvider.notifier).guardar(nueva);
  } on ReservaConConflicto catch (e) {
    if (context.mounted) _avisoEn(context, e.toString());
  }
}

class _ReservaDetalle extends ConsumerWidget {
  const _ReservaDetalle({required this.reservaId});
  final String reservaId;

  void _aviso(BuildContext context, String mensaje) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));

  Future<void> _cambiarEstado(BuildContext context, WidgetRef ref, Reserva r, EstadoReserva nuevo) =>
      cambiarEstadoReserva(context, ref, r, nuevo);

  /// Asigna (o quita) a alguien en una de las plazas de masajista de UNA partida de la reserva.
  Future<void> _asignar(BuildContext context, WidgetRef ref, Reserva r, String partidaId, int indice, String? personaId) async {
    final p = r.partidas.firstWhere((x) => x.id == partidaId);
    final equipo = [for (var i = 0; i < p.terapeutasRequeridos; i++) i < p.personalIds.length ? p.personalIds[i] : null];
    equipo[indice] = personaId;
    final nueva = r.copyWith(
      partidas: [
        for (final x in r.partidas)
          if (x.id == p.id) x.copyWith(personalIds: [for (final id in equipo) ?id]) else x,
      ],
    );
    try {
      await ref.read(reservasProvider.notifier).guardar(nueva);
    } on ReservaConConflicto catch (e) {
      if (context.mounted) _aviso(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(reservasProvider).value?.where((x) => x.id == reservaId).firstOrNull;
    if (r == null) return const AlertDialog(content: Text('La reserva ya no existe.'));

    // En orden de hora, para que una visita con varios servicios se lea de principio a fin.
    final partidas = [...r.partidas]..sort((a, b) => a.inicio.compareTo(b.inicio));
    final varios = partidas.length > 1;
    final primera = partidas.first;

    final cliente = ref.watch(clientesProvider).value?.where((c) => c.id == r.clienteId).firstOrNull;
    final cabinas = ref.watch(cabinasProvider).value ?? const <Cabina>[];
    final personal = ref.watch(personalProvider).value ?? const <Personal>[];
    final servicios = ref.watch(serviciosProvider).value ?? const <Servicio>[];
    final fotos = ref.watch(fotosDisponiblesProvider).value ?? const <String>{};
    final otras = ref.watch(reservasProvider).value ?? const <Reserva>[];
    final puedeEditar = !r.estado.esFinal;

    Servicio? servicioDe(Partida p) => servicios.where((s) => s.id == p.servicioId).firstOrNull;
    IconData iconoDe(Partida p) => servicioDe(p)?.categoria.icono ?? Icons.spa_outlined;
    String lugarDe(Partida p) => p.lugar == Lugar.temazcal
        ? 'Temazcal'
        : [for (final id in p.cabinaIds) cabinas.where((c) => c.id == id).firstOrNull?.nombre ?? 'Cabina'].join(' y ');

    // ¿Esa persona ya tiene algo a esa hora? Se revisa contra las demás reservas vivas.
    String ocupada(String id, Partida p) {
      final choques = otras
          .where((x) => x.id != r.id && x.estado.ocupa)
          .expand((x) => x.partidas)
          .any((o) => o.personalIds.contains(id) && o.inicio.isBefore(p.fin) && p.inicio.isBefore(o.fin) &&
              !(o.grupal && p.grupal && o.servicioId == p.servicioId && o.inicio == p.inicio));
      return choques ? ' (ocupada a esa hora)' : '';
    }

    /// Hora, lugar, personas y zonas de un servicio de la visita.
    List<Widget> infoDe(int k, Partida p) => [
      if (varios)
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Row(
            children: [
              Expanded(child: Text('${k + 1}. ${p.servicioNombre}', style: const TextStyle(fontWeight: FontWeight.w700))),
              if (p.precioCentavos > 0) Text(formatearPesos(p.precioCentavos), style: context.metaStyle),
            ],
          ),
        ),
      _Dato(
        Icons.schedule,
        varios
            ? '${horaLocal(p.inicio)} a ${horaLocal(p.fin)}'
            : '${formatearFechaLarga(p.inicio)}\n${horaLocal(p.inicio)} a ${horaLocal(p.fin)} (más ${p.limpiezaMin} min de limpieza)',
      ),
      _Dato(p.lugar == Lugar.temazcal ? Icons.local_fire_department_outlined : Icons.meeting_room_outlined, lugarDe(p)),
      if (p.lugar == Lugar.temazcal && p.grupal && puedeEditar) ...[
        const SizedBox(height: 4),
        AppDropdownField<int>(
          key: ValueKey('personas-${p.personas}'),
          label: 'Personas en la sesión',
          icon: Icons.groups_outlined,
          value: p.personas,
          items: [
            // Lo que cabe: el cupo menos lo que ya tienen las demás reservas de la misma sesión.
            for (var i = 1; i <= (p.capacidad - ocupadosPorOtras(otras, p, r.id)).clamp(p.personas, p.capacidad); i++)
              DropdownMenuItem(value: i, child: Text('$i')),
          ],
          onChanged: (v) {
            if (v != null && v != p.personas) cambiarPersonasReserva(context, ref, r, p.id, v);
          },
        ),
        const SizedBox(height: 8),
      ] else if (p.personas > 1)
        _Dato(Icons.groups_outlined, '${p.personas} personas'),
      if (p.zonas != null) _Dato(Icons.accessibility_new_outlined, '${p.zonas} zona${p.zonas == 1 ? '' : 's'}'),
    ];

    /// Quién da cada servicio: una plaza por masajista que admite.
    List<Widget> equipoDe(int k, Partida p) {
      final tipo = p.lugar == Lugar.temazcal ? TipoPersonal.temazcalero : TipoPersonal.masajista;
      final elegibles = [for (final x in personal) if (x.activo && x.tipo == tipo) x];
      final equipo = [for (var i = 0; i < p.terapeutasRequeridos; i++) i < p.personalIds.length ? p.personalIds[i] : null];
      return [
        for (var i = 0; i < equipo.length; i++) ...[
          AppDropdownField<String?>(
            // El primer servicio conserva la llave de siempre; los demás llevan la suya.
            key: ValueKey(k == 0 ? 'asignar$i-${equipo[i]}' : 'asignar-p$k-$i-${equipo[i]}'),
            label: '${equipo.length == 1 ? tipo.etiqueta : '${tipo.etiqueta} ${i + 1}'}${varios ? ' · ${p.servicioNombre}' : ''}',
            icon: Icons.person_outline,
            value: equipo[i],
            items: [
              const DropdownMenuItem(value: null, child: Text('Sin asignar')),
              for (final x in elegibles)
                if (!equipo.indexed.any((e) => e.$1 != i && e.$2 == x.id))
                  DropdownMenuItem(value: x.id, child: Text('${x.nombre}${ocupada(x.id, p)}')),
              // Quien ya está asignado siempre debe poder mostrarse, esté o no entre los activos.
              if (equipo[i] != null && !elegibles.any((x) => x.id == equipo[i]))
                DropdownMenuItem(value: equipo[i], child: Text(nombreDeAsignada(personal, equipo[i]!))),
            ],
            onChanged: puedeEditar ? (v) => _asignar(context, ref, r, p.id, i, v) : null,
          ),
          const SizedBox(height: 8),
        ],
      ];
    }

    final porCotizar = r.totalCentavos == 0 && partidas.any((p) => servicioDe(p)?.tipoPrecio == TipoPrecio.segunValoracion);

    return AlertDialog(
      scrollable: true,
      contentPadding: EdgeInsets.zero,
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(Tokens.radius)),
              // Una foto por servicio de la visita, lado a lado.
              child: Row(
                children: [
                  for (final p in partidas)
                    Expanded(
                      child: FotoOMarcador(
                        ruta: rutaFoto(fotos, CarpetaFotos.servicios, p.servicioNombre),
                        icono: iconoDe(p),
                        proporcion: 21 / 9 * partidas.length,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(partidas.map((p) => p.servicioNombre).join(' + '), style: context.sectionTitle),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(avatar: Icon(iconoEstado(r.estado), size: 18), label: Text(r.estado.etiqueta)),
                  ),
                  const SizedBox(height: 8),
                  _Dato(Icons.person_outline, cliente == null ? 'Cliente' : '${cliente.nombre} · ${formatearTelefono(cliente.telefono)}'),
                  if (varios) _Dato(Icons.event_outlined, formatearFechaLarga(primera.inicio)),
                  for (var k = 0; k < partidas.length; k++) ...infoDe(k, partidas[k]),
                  _Dato(
                    Icons.payments_outlined,
                    porCotizar ? 'Según valoración' : '${varios ? 'Total ' : ''}${formatearPesos(r.totalCentavos)}',
                  ),
                  if (r.notas.isNotEmpty) _Dato(Icons.sticky_note_2_outlined, r.notas),
                  if (r.motivoCancelacion.isNotEmpty) _Dato(Icons.cancel_outlined, 'Motivo: ${r.motivoCancelacion}'),
                  _Dato(Icons.badge_outlined, 'Capturada por ${r.creadaPor}'),
                  const Divider(height: 24),
                  SeccionPago(reserva: r),
                  const Divider(height: 24),
                  const SizedBox(height: 12),
                  for (var k = 0; k < partidas.length; k++) ...equipoDe(k, partidas[k]),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      for (final e in r.estado.siguientes)
                        PillButton(
                          label: switch (e) {
                            EstadoReserva.confirmada => 'Confirmar',
                            EstadoReserva.llego => 'Llegó',
                            EstadoReserva.enServicio => 'Iniciar servicio',
                            EstadoReserva.atendida => 'Terminar',
                            EstadoReserva.noAsistio => 'No asistió',
                            EstadoReserva.cancelada => 'Cancelar',
                            EstadoReserva.programada => 'Programada',
                          },
                          icon: iconoEstado(e),
                          tone: switch (e) {
                            EstadoReserva.confirmada || EstadoReserva.atendida => ActionTone.confirm,
                            EstadoReserva.cancelada => ActionTone.cancel,
                            EstadoReserva.noAsistio => ActionTone.warn,
                            _ => ActionTone.primary,
                          },
                          onPressed: () => _cambiarEstado(context, ref, r, e),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (r.estado == EstadoReserva.programada || r.estado == EstadoReserva.confirmada)
          TextButton.icon(
            icon: const Icon(Icons.edit_calendar_outlined),
            label: const Text('Mover o editar'),
            onPressed: () async {
              final guardada = await pedirReserva(context, existente: r);
              if (guardada == true && context.mounted) Navigator.pop(context);
            },
          ),
        // Cancelada o sin asistencia ya no hay cita que confirmar ni recordar.
        if (r.estado.ocupa)
          TextButton.icon(
            icon: const Icon(Icons.send_outlined),
            label: const Text('Aviso al cliente'),
            onPressed: () => verAvisoCliente(context, r),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      ],
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.icono, this.texto);
  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: Text(texto)),
        ],
      ),
    );
  }
}

/// Pide el motivo de una cancelación. Es un widget con estado propio (y no un diálogo armado en
/// una función) para que su campo de texto se libere cuando el diálogo ya terminó de cerrarse.
class _MotivoDialogo extends StatefulWidget {
  const _MotivoDialogo({this.titulo = 'Cancelar reserva'});
  final String titulo;

  @override
  State<_MotivoDialogo> createState() => _MotivoDialogoState();
}

class _MotivoDialogoState extends State<_MotivoDialogo> {
  final _ctl = TextEditingController();
  final _clave = GlobalKey<FormState>();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: widget.titulo,
      etiquetaGuardar: widget.titulo,
      tono: ActionTone.cancel,
      onGuardar: () {
        if (_clave.currentState!.validate()) Navigator.pop(context, _ctl.text.trim());
      },
      child: Form(
        key: _clave,
        child: SizedBox(
          width: 380,
          child: AppTextField(
            label: 'Motivo',
            icon: Icons.edit_note,
            controller: _ctl,
            minLines: 1,
            maxLines: 3,
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Escribe el motivo' : null,
          ),
        ),
      ),
    );
  }
}
