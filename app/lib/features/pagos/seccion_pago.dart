import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/fechas.dart';
import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../agenda/modelos_reserva.dart';
import '../auth/auth_repository.dart';
import '../clientes/clientes.dart' show ahoraProvider;
import 'movimientos.dart';

/// Ícono de cada estado de cobro. Siempre va con su texto: el ícono o el color solos no bastan.
IconData iconoPago(EstadoPago e) => switch (e) {
  EstadoPago.sinPago => Icons.money_off_outlined,
  EstadoPago.anticipo => Icons.timelapse,
  EstadoPago.pagado => Icons.paid_outlined,
};

/// Cobros de una reserva: cuánto se debe, cuánto se ha recibido, los movimientos y los botones
/// para registrar un pago. La app NO cobra: aquí solo se anota lo que el cliente ya pagó.
///
/// Registrar pagos y anticipos lo puede hacer recepción; anular y devolver, solo el administrador.
class SeccionPago extends ConsumerWidget {
  const SeccionPago({super.key, required this.reserva});
  final Reserva reserva;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final esAdmin = ref.watch(sesionProvider)?.esAdministrador ?? false;
    final todos = ref.watch(movimientosProvider).value ?? const <Movimiento>[];
    final suyos = [for (final m in todos) if (m.reservaId == reserva.id) m]..sort((a, b) => a.fecha.compareTo(b.fecha));
    final total = reserva.totalCentavos;
    final neto = suyos.fold<int>(0, (a, m) => a + m.montoCentavos);
    final estado = estadoPago(total, neto);
    final saldo = total - neto;

    // Una reserva cerrada sin dinero pendiente de resolver no necesita botones de cobro.
    final puedeCobrar = reserva.estado != EstadoReserva.cancelada && reserva.estado != EstadoReserva.noAsistio && (total == 0 || saldo > 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Pago', style: context.sectionTitle),
            const SizedBox(width: 10),
            Chip(avatar: Icon(iconoPago(estado), size: 18), label: Text(estado.etiqueta)),
          ],
        ),
        Text(
          total == 0
              ? 'Precio por cotizar · recibido ${formatearPesos(neto)}'
              : 'Recibido ${formatearPesos(neto)} de ${formatearPesos(total)}'
                    '${saldo > 0 ? ' · saldo ${formatearPesos(saldo)}' : ''}',
          style: context.metaStyle,
        ),
        if ((reserva.estado == EstadoReserva.cancelada || reserva.estado == EstadoReserva.noAsistio) && neto > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'La reserva está ${reserva.estado.etiqueta.toLowerCase()} y tiene ${formatearPesos(neto)} recibidos: '
              'decide con el administrador si se devuelven o se retienen.',
              style: const TextStyle(color: Tokens.semanticAmber),
            ),
          ),
        if (suyos.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final m in suyos)
            _FilaMovimiento(
              movimiento: m,
              anulado: estaAnulado(suyos, m),
              alAnular: esAdmin && (m.tipo == TipoMovimiento.anticipo || m.tipo == TipoMovimiento.pago) && !estaAnulado(suyos, m)
                  ? () => _pedir(context, ref, _Modo.anular, original: m, neto: neto)
                  : null,
            ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (puedeCobrar)
              OutlinedButton.icon(
                icon: const Icon(Icons.add_card),
                label: const Text('Registrar pago'),
                onPressed: () => _pedir(context, ref, _Modo.cobrar, neto: neto),
              ),
            if (esAdmin && neto > 0)
              OutlinedButton.icon(
                icon: const Icon(Icons.undo),
                label: const Text('Devolución'),
                onPressed: () => _pedir(context, ref, _Modo.devolver, neto: neto),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _pedir(BuildContext context, WidgetRef ref, _Modo modo, {Movimiento? original, required int neto}) {
    return showDialog<void>(
      context: context,
      builder: (_) => _MovimientoDialogo(reserva: reserva, modo: modo, original: original, neto: neto),
    );
  }
}

class _FilaMovimiento extends StatelessWidget {
  const _FilaMovimiento({required this.movimiento, required this.anulado, this.alAnular});
  final Movimiento movimiento;
  final bool anulado;
  final VoidCallback? alAnular;

  @override
  Widget build(BuildContext context) {
    final m = movimiento;
    final signo = m.montoCentavos < 0 ? '−' : '+';
    final texto = '${m.tipo.etiqueta} · ${m.forma.etiqueta} · $signo${formatearPesos(m.montoCentavos.abs())}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  anulado ? '$texto · anulado' : texto,
                  style: TextStyle(decoration: anulado ? TextDecoration.lineThrough : null),
                ),
                Text(
                  '${formatearFechaHora(m.fecha)} · ${m.registradoPor}${m.nota.isEmpty ? '' : ' · ${m.nota}'}',
                  style: context.metaStyle.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          if (alAnular != null) TextButton(onPressed: alAnular, child: const Text('Anular')),
        ],
      ),
    );
  }
}

enum _Modo { cobrar, devolver, anular }

/// Captura de un movimiento: cobrar (anticipo o pago), devolver o anular uno anterior.
class _MovimientoDialogo extends ConsumerStatefulWidget {
  const _MovimientoDialogo({required this.reserva, required this.modo, required this.neto, this.original});
  final Reserva reserva;
  final _Modo modo;
  final int neto;
  final Movimiento? original;

  @override
  ConsumerState<_MovimientoDialogo> createState() => _MovimientoDialogoState();
}

class _MovimientoDialogoState extends ConsumerState<_MovimientoDialogo> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _monto;
  final _nota = TextEditingController();
  late TipoMovimiento _tipo;
  FormaPago _forma = FormaPago.efectivo;
  String? _error;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final saldo = widget.reserva.totalCentavos - widget.neto;
    // Antes de que empiece el servicio lo normal es un anticipo; después, el pago.
    _tipo = widget.reserva.estado == EstadoReserva.programada || widget.reserva.estado == EstadoReserva.confirmada
        ? TipoMovimiento.anticipo
        : TipoMovimiento.pago;
    final sugerido = switch (widget.modo) {
      _Modo.cobrar => saldo > 0 ? saldo : 0,
      _Modo.devolver => widget.neto,
      _Modo.anular => widget.original!.montoCentavos.abs(),
    };
    _monto = TextEditingController(text: sugerido <= 0 ? '' : (sugerido % 100 == 0 ? '${sugerido ~/ 100}' : (sugerido / 100).toStringAsFixed(2)));
  }

  @override
  void dispose() {
    _monto.dispose();
    _nota.dispose();
    super.dispose();
  }

  String get _titulo => switch (widget.modo) {
    _Modo.cobrar => 'Registrar pago',
    _Modo.devolver => 'Registrar devolución',
    _Modo.anular => 'Anular movimiento',
  };

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    final pesos = leerPesos(_monto.text) ?? 0;
    final original = widget.original;
    final m = Movimiento(
      id: const Uuid().v7(),
      reservaId: widget.reserva.id,
      tipo: switch (widget.modo) {
        _Modo.cobrar => _tipo,
        _Modo.devolver => TipoMovimiento.devolucion,
        _Modo.anular => TipoMovimiento.anulacion,
      },
      montoCentavos: switch (widget.modo) {
        _Modo.cobrar => pesos,
        _Modo.devolver => -pesos,
        _Modo.anular => -original!.montoCentavos,
      },
      forma: widget.modo == _Modo.anular ? original!.forma : _forma,
      fecha: ref.read(ahoraProvider),
      registradoPor: ref.read(sesionProvider)?.nombre ?? '',
      nota: _nota.text.trim(),
      anulaId: original?.id,
    );
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await ref.read(movimientosProvider.notifier).registrar(m, totalCentavos: widget.reserva.totalCentavos);
      if (mounted) Navigator.pop(context);
    } on MovimientoInvalido catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final anular = widget.modo == _Modo.anular;
    final original = widget.original;
    return AppDialog(
      titulo: _titulo,
      etiquetaGuardar: _guardando ? 'Guardando…' : (anular ? 'Anular' : 'Guardar'),
      tono: widget.modo == _Modo.cobrar ? ActionTone.primary : ActionTone.warn,
      onGuardar: () => _guardando ? null : _guardar(),
      child: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (anular && original != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Se anulará ${original.tipo.etiqueta.toLowerCase()} de ${formatearPesos(original.montoCentavos)} '
                    '(${original.forma.etiqueta}). El movimiento original queda en el registro.',
                  ),
                ),
              if (widget.modo == _Modo.cobrar) ...[
                AppDropdownField<TipoMovimiento>(
                  key: ValueKey('tipo-$_tipo'),
                  label: 'Tipo',
                  icon: Icons.label_outline,
                  value: _tipo,
                  items: const [
                    DropdownMenuItem(value: TipoMovimiento.anticipo, child: Text('Anticipo')),
                    DropdownMenuItem(value: TipoMovimiento.pago, child: Text('Pago')),
                  ],
                  onChanged: (v) => setState(() => _tipo = v ?? _tipo),
                ),
                const SizedBox(height: 12),
              ],
              if (!anular) ...[
                AppTextField(
                  label: 'Monto',
                  icon: Icons.attach_money,
                  controller: _monto,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\$]'))],
                  validator: (v) {
                    final c = leerPesos(v ?? '');
                    return (c == null || c <= 0) ? 'Escribe un monto válido' : null;
                  },
                ),
                const SizedBox(height: 12),
                AppDropdownField<FormaPago>(
                  label: 'Forma de pago',
                  icon: Icons.payments_outlined,
                  value: _forma,
                  items: [for (final f in FormaPago.values) DropdownMenuItem(value: f, child: Text(f.etiqueta))],
                  onChanged: (v) => setState(() => _forma = v ?? _forma),
                ),
                const SizedBox(height: 12),
              ],
              AppTextField(
                label: widget.modo == _Modo.cobrar ? 'Nota (opcional)' : 'Motivo',
                icon: Icons.edit_note,
                controller: _nota,
                minLines: 1,
                maxLines: 3,
                validator: widget.modo == _Modo.cobrar ? null : (v) => (v == null || v.trim().isEmpty) ? 'Escribe el motivo' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Tokens.semanticRed)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
