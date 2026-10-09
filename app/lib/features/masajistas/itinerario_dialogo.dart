import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/fechas.dart';
import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../agenda/reservas_repository.dart';
import '../cabinas/cabinas.dart';
import '../clientes/clientes.dart';
import '../servicios/imagenes.dart';
import 'itinerario.dart';
import 'personal.dart';

/// Abre el itinerario de una persona: lo que le toca dar, de un día o de la semana, en una tabla.
/// Se puede copiar como texto o bajar en PDF para pasárselo. Es de uso interno.
Future<void> verItinerario(BuildContext context, Personal persona) {
  return showDialog<void>(context: context, builder: (_) => _ItinerarioDialogo(persona: persona));
}

class _ItinerarioDialogo extends ConsumerStatefulWidget {
  const _ItinerarioDialogo({required this.persona});
  final Personal persona;

  @override
  ConsumerState<_ItinerarioDialogo> createState() => _ItinerarioDialogoState();
}

class _ItinerarioDialogoState extends ConsumerState<_ItinerarioDialogo> {
  late DateTime _dia = inicioDelDia(ref.read(ahoraProvider));
  bool _semana = false;

  DateTime get _desde => _semana ? inicioDeSemana(_dia) : _dia;
  DateTime get _hasta => DateTime(_desde.year, _desde.month, _desde.day + (_semana ? 7 : 1));

  void _mover(int sentido) =>
      setState(() => _dia = DateTime(_dia.year, _dia.month, _dia.day + (_semana ? 7 : 1) * sentido));

  List<FilaItinerario> _filas() {
    final reservas = ref.watch(reservasProvider).value ?? const [];
    return construirItinerario(
      personalId: widget.persona.id,
      reservas: reservas,
      nombresClientes: {for (final c in ref.watch(clientesProvider).value ?? const <Cliente>[]) c.id: c.nombre},
      nombresCabinas: {for (final c in ref.watch(cabinasProvider).value ?? const <Cabina>[]) c.id: c.nombre},
      nombresPersonal: {for (final p in ref.watch(personalProvider).value ?? const <Personal>[]) p.id: p.nombre},
      desde: _desde,
      hasta: _hasta,
    );
  }

  Future<void> _descargar(List<FilaItinerario> filas) async {
    try {
      final logo = (await rootBundle.load('assets/logo_recortado.png')).buffer.asUint8List();
      final bytes = await generarItinerarioPdf(widget.persona.nombre, filas, _desde, _hasta, logo: logo);
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'itinerario-${slug(widget.persona.nombre)}-${fechaIso(_desde)}.pdf',
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo descargar el PDF: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final filas = _filas();
    final dias = porDia(filas);
    final unidad = _semana ? 'Semana' : 'Día';

    return AlertDialog(
      scrollable: true,
      title: Row(
        children: [
          AvatarOIniciales(nombre: widget.persona.nombre, ruta: null, radio: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Itinerario · ${widget.persona.nombre}', style: context.sectionTitle),
                Text(widget.persona.tipo.etiqueta, style: context.metaStyle),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 720,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(tooltip: '$unidad anterior', icon: const Icon(Icons.chevron_left), onPressed: () => _mover(-1)),
                OutlinedButton(
                  onPressed: () => setState(() => _dia = inicioDelDia(ref.read(ahoraProvider))),
                  child: const Text('Hoy'),
                ),
                IconButton(tooltip: '$unidad siguiente', icon: const Icon(Icons.chevron_right), onPressed: () => _mover(1)),
                Text(etiquetaTramo(_desde, _hasta), style: context.sectionTitle),
              ],
            ),
            const SizedBox(height: 8),
            // Fuera del Wrap a propósito: el cuadro de diálogo mide a sus hijos antes de dibujarlos y
            // el selector segmentado no sabe medirse dentro de un Wrap (lanza un error de diseño).
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Día')),
                  ButtonSegment(value: true, label: Text('Semana')),
                ],
                selected: {_semana},
                onSelectionChanged: (s) => setState(() => _semana = s.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: Tokens.accent.withValues(alpha: 0.3),
                  selectedForegroundColor: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (filas.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('Sin servicios asignados ${_semana ? 'esta semana' : 'este día'}.', style: context.metaStyle)),
              )
            else
              for (final e in dias.entries) ...[
                if (_semana)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 6),
                    child: Text(etiquetaTramo(e.key, DateTime(e.key.year, e.key.month, e.key.day + 1)), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                _Tabla(filas: e.value),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 4),
            Text('Uso interno: lleva servicio, cliente y lugar; nunca teléfonos ni pagos.', style: context.metaStyle),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
        OutlinedButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Copiar texto'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: itinerarioTexto(widget.persona.nombre, filas, _desde, _hasta)));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Itinerario copiado')));
            }
          },
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.download),
          label: const Text('Descargar PDF'),
          onPressed: () => _descargar(filas),
        ),
      ],
    );
  }
}

class _Tabla extends StatelessWidget {
  const _Tabla({required this.filas});
  final List<FilaItinerario> filas;

  @override
  Widget build(BuildContext context) {
    final linea = Theme.of(context).colorScheme.outline.withValues(alpha: 0.35);
    Widget celda(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), child: child);
    Widget titulo(String t) => celda(Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)));

    return Table(
      columnWidths: const {
        0: FixedColumnWidth(104),
        1: FlexColumnWidth(2.4),
        2: FlexColumnWidth(2),
        3: FlexColumnWidth(1.6),
        4: FixedColumnWidth(54),
      },
      border: TableBorder.all(color: linea, borderRadius: BorderRadius.circular(Tokens.radius)),
      children: [
        TableRow(
          decoration: BoxDecoration(color: Tokens.accent.withValues(alpha: Tokens.fillAlpha)),
          children: [titulo('Hora'), titulo('Servicio'), titulo('Cliente'), titulo('Lugar'), titulo('Pers.')],
        ),
        for (final f in filas)
          TableRow(
            children: [
              celda(Text(f.horas, style: const TextStyle(fontWeight: FontWeight.w700))),
              celda(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(f.servicio), Text(f.estado.etiqueta, style: context.metaStyle.copyWith(fontSize: 11))],
                ),
              ),
              celda(Text(f.esSesion ? '${f.clientes} (${f.reservas} reserva${f.reservas == 1 ? '' : 's'})' : f.clientes)),
              celda(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.lugar),
                    if (f.con.isNotEmpty) Text('con ${f.con}', style: context.metaStyle.copyWith(fontSize: 11)),
                  ],
                ),
              ),
              celda(Text('${f.personas}')),
            ],
          ),
      ],
    );
  }
}
