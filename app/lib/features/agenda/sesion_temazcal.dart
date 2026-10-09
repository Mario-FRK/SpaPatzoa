import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fechas.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../clientes/clientes.dart';
import '../masajistas/personal.dart';
import 'modelos_reserva.dart';
import 'motor_reservas.dart';
import 'reserva_detalle.dart';
import 'reserva_dialogo.dart';
import 'reservas_repository.dart';

/// Sesión de temazcal comunitario: se abre con una reserva y se le van AGREGANDO o QUITANDO
/// personas. Cada persona (o grupo) es una reserva propia —con su cliente, su estado y su
/// precio—, pero aquí se ven y se manejan juntas, porque a la hora de la sesión es un solo grupo.
Future<void> verSesionTemazcal(BuildContext context, {required String servicioId, required DateTime inicio}) {
  return showDialog<void>(context: context, builder: (_) => _SesionTemazcal(servicioId: servicioId, inicio: inicio));
}

class _SesionTemazcal extends ConsumerWidget {
  const _SesionTemazcal({required this.servicioId, required this.inicio});
  final String servicioId;
  final DateTime inicio;

  /// La partida de [r] que pertenece a esta sesión (una reserva puede tener otras partidas aparte).
  Partida _enSesion(Reserva r) =>
      r.partidas.firstWhere((p) => p.grupal && p.servicioId == servicioId && p.inicio == inicio);

  /// Asigna (o quita) al temazcalero en TODAS las reservas de la sesión: dirige a todo el grupo.
  Future<void> _asignar(BuildContext context, WidgetRef ref, List<Reserva> miembros, String? personaId) async {
    try {
      for (final r in miembros.where((x) => !x.estado.esFinal)) {
        final p = _enSesion(r);
        await ref.read(reservasProvider.notifier).guardar(
          r.copyWith(
            partidas: [for (final x in r.partidas) if (x.id == p.id) x.copyWith(personalIds: [?personaId]) else x],
          ),
        );
      }
    } on ReservaConConflicto catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todas = ref.watch(reservasProvider).value ?? const <Reserva>[];
    final clientes = {for (final c in ref.watch(clientesProvider).value ?? const <Cliente>[]) c.id: c};
    final temazcaleros = [
      for (final p in ref.watch(personalProvider).value ?? const <Personal>[])
        if (p.activo && p.tipo == TipoPersonal.temazcalero) p,
    ];

    // Las reservas vivas de esta sesión. Si todas se quitan, la sesión desaparece (no hay sesión sin gente).
    final miembros = [
      for (final r in todas)
        if (r.estado.ocupa && r.partidas.any((p) => p.grupal && p.servicioId == servicioId && p.inicio == inicio)) r,
    ];
    if (miembros.isEmpty) {
      return AlertDialog(
        title: const Text('Sesión sin personas'),
        content: const Text('Ya no queda nadie en esta sesión. Se puede abrir otra desde "Nueva reserva".'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')) ],
      );
    }

    final base = _enSesion(miembros.first);
    final ocupados = miembros.fold<int>(0, (a, r) => a + _enSesion(r).personas);
    final libres = base.capacidad - ocupados;
    final temazcaleroComun = miembros.every((r) => _enSesion(r).personalIds.firstOrNull == base.personalIds.firstOrNull)
        ? base.personalIds.firstOrNull
        : null;

    return AlertDialog(
      title: Text('${base.servicioNombre} · ${horaLocal(base.inicio)}'),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(libres > 0 ? Icons.groups_outlined : Icons.block, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    libres > 0
                        ? '$ocupados de ${base.capacidad} lugares ocupados · quedan $libres'
                        : 'Sesión llena: $ocupados de ${base.capacidad} lugares',
                    style: context.sectionTitle,
                  ),
                ),
              ],
            ),
            Text('${horaLocal(base.inicio)} a ${horaLocal(base.fin)} (más ${base.limpiezaMin} min de limpieza)', style: context.metaStyle),
            const SizedBox(height: 12),
            AppDropdownField<String?>(
              key: ValueKey('temazcalero-$temazcaleroComun'),
              label: 'Temazcalero de la sesión',
              icon: Icons.person_outline,
              value: temazcaleroComun,
              items: [
                const DropdownMenuItem(value: null, child: Text('Sin asignar')),
                for (final t in temazcaleros) DropdownMenuItem(value: t.id, child: Text(t.nombre)),
              ],
              onChanged: (v) => _asignar(context, ref, miembros, v),
            ),
            const SizedBox(height: 12),
            for (final r in miembros) ...[
              _FilaPersona(
                reserva: r,
                nombre: clientes[r.clienteId]?.nombre ?? 'Cliente',
                hayLugar: libres > 0,
                alAbrir: () => verReserva(context, r.id),
                partida: _enSesion(r),
                alCambiar: (n) => cambiarPersonasReserva(context, ref, r, _enSesion(r).id, n),
                alQuitar: () => cambiarEstadoReserva(context, ref, r, EstadoReserva.cancelada, tituloMotivo: 'Quitar de la sesión'),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
        PillButton(
          label: 'Agregar persona',
          icon: Icons.person_add_alt,
          onPressed: libres > 0
              ? () => pedirReserva(context, dia: base.inicio, minutoInicial: Horario.minutosDelDia(base.inicio), servicioId: servicioId)
              : null,
        ),
      ],
    );
  }
}

/// Una reserva dentro de la sesión, con - y + para ajustar cuántas personas trae.
/// Bajar de 1 a 0 equivale a quitarla de la sesión (pide motivo).
class _FilaPersona extends StatelessWidget {
  const _FilaPersona({
    required this.reserva,
    required this.partida,
    required this.nombre,
    required this.hayLugar,
    required this.alAbrir,
    required this.alCambiar,
    required this.alQuitar,
  });

  final Reserva reserva;

  /// La partida de esta reserva que está en la sesión.
  final Partida partida;
  final String nombre;
  final bool hayLugar;
  final VoidCallback alAbrir;
  final void Function(int personas) alCambiar;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    final p = partida;
    final editable = !reserva.estado.esFinal;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      onTap: alAbrir,
      child: Row(
        children: [
          Icon(iconoEstado(reserva.estado)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(reserva.estado.etiqueta, style: context.metaStyle),
              ],
            ),
          ),
          if (editable) ...[
            IconButton(
              tooltip: p.personas > 1 ? 'Una persona menos' : 'Quitar de la sesión',
              icon: Icon(p.personas > 1 ? Icons.remove_circle_outline : Icons.person_remove_outlined),
              onPressed: () => p.personas > 1 ? alCambiar(p.personas - 1) : alQuitar(),
            ),
            Text('${p.personas}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            IconButton(
              tooltip: 'Una persona más',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: hayLugar ? () => alCambiar(p.personas + 1) : null,
            ),
          ] else
            Text('${p.personas} persona${p.personas == 1 ? '' : 's'}'),
        ],
      ),
    );
  }
}
