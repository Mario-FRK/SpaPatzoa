import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../agenda/modelos_reserva.dart';
import '../cabinas/cabinas.dart';
import '../clientes/clientes.dart';
import '../servicios/imagenes.dart';
import '../servicios/modelos_servicio.dart';
import 'aviso_cliente.dart';

/// ¿Se dibuja la vista previa del PDF? Siempre sí en la app; las pruebas la apagan porque el
/// visor depende de un plugin nativo y anima sin parar.
final avisoVistaPreviaProvider = Provider<bool>((ref) => true);

/// Abre el aviso al cliente de una reserva: confirmación o recordatorio, con la foto de su
/// servicio y de su cabina, listo para descargar o compartir, y el mismo texto para copiar.
Future<void> verAvisoCliente(BuildContext context, Reserva reserva) {
  return showDialog<void>(context: context, builder: (_) => _AvisoDialogo(reserva: reserva));
}

/// Imágenes que lleva el aviso. Cualquiera puede faltar.
class _Imagenes {
  const _Imagenes({this.logo, this.servicio, this.servicios = const [], this.cabina, this.cabinaSinFoto});
  final Uint8List? logo;

  /// La foto del servicio principal (el primero de la visita).
  final Uint8List? servicio;

  /// Una foto por servicio de la visita, en orden de hora (para el aviso con varios servicios).
  final List<Uint8List?> servicios;
  final Uint8List? cabina;

  /// Nombre de la cabina cuando su foto aún no está cargada (para avisarlo en pantalla).
  final String? cabinaSinFoto;
}

class _AvisoDialogo extends ConsumerStatefulWidget {
  const _AvisoDialogo({required this.reserva});
  final Reserva reserva;

  @override
  ConsumerState<_AvisoDialogo> createState() => _AvisoDialogoState();
}

class _AvisoDialogoState extends ConsumerState<_AvisoDialogo> {
  TipoAviso _tipo = TipoAviso.confirmacion;
  late final Future<_Imagenes> _imagenes = _cargarImagenes();
  late final Future<DatosAviso> _datos = _armarDatos();

  /// Datos e imágenes juntos y cargados UNA sola vez: si el futuro se armara dentro de build, cada
  /// cambio de pestaña volvería a cargar todo y a regenerar el PDF desde cero.
  late final Future<(DatosAviso, _Imagenes)> _todo = Future.wait([_datos, _imagenes]).then((r) => (r[0] as DatosAviso, r[1] as _Imagenes));

  Future<Uint8List?> _bytes(String? ruta) async {
    if (ruta == null) return null;
    try {
      return (await rootBundle.load(ruta)).buffer.asUint8List();
    } catch (_) {
      return null; // una foto que no se puede leer se omite; el aviso sale igual
    }
  }

  /// Los servicios de la visita, de la hora más temprana a la más tarde.
  List<Partida> get _partidas => [...widget.reserva.partidas]..sort((a, b) => a.inicio.compareTo(b.inicio));

  Future<DatosAviso> _armarDatos() async {
    final partidas = _partidas;
    final p = partidas.first;
    final clientes = await ref.read(clientesProvider.future);
    final cabinas = await ref.read(cabinasProvider.future);
    final cliente = clientes.where((c) => c.id == widget.reserva.clienteId).firstOrNull;
    String lugarDe(Partida x) => x.lugar == Lugar.temazcal
        ? 'Temazcal'
        : [for (final id in x.cabinaIds) cabinas.where((c) => c.id == id).firstOrNull?.nombre ?? 'Cabina'].join(' y ');
    return DatosAviso(
      cliente: cliente?.nombre ?? '',
      servicio: p.servicioNombre,
      inicio: p.inicio,
      duracionMin: p.duracionMin,
      lugar: lugarDe(p),
      personas: p.personas,
      adicionales: [
        for (final q in partidas.skip(1))
          LineaAviso(
            servicio: q.servicioNombre,
            inicio: q.inicio,
            duracionMin: q.duracionMin,
            lugar: lugarDe(q),
            personas: q.personas,
          ),
      ],
    );
  }

  Future<_Imagenes> _cargarImagenes() async {
    final partidas = _partidas;
    final p = partidas.first;
    final fotos = await ref.read(fotosDisponiblesProvider.future);
    final cabinas = await ref.read(cabinasProvider.future);
    // La foto de la cabina que sale en el aviso es la del primer servicio que ocupa una.
    final conCabina = partidas.where((x) => x.cabinaIds.isNotEmpty).firstOrNull;
    final primeraCabina = conCabina == null ? null : cabinas.where((c) => c.id == conCabina.cabinaIds.first).firstOrNull;
    final rutaCabina = primeraCabina == null ? null : rutaFoto(fotos, CarpetaFotos.cabinas, primeraCabina.nombre);
    return _Imagenes(
      logo: await _bytes('assets/logo_recortado.png'),
      servicio: await _bytes(rutaFoto(fotos, CarpetaFotos.servicios, p.servicioNombre)),
      servicios: [for (final x in partidas) await _bytes(rutaFoto(fotos, CarpetaFotos.servicios, x.servicioNombre))],
      cabina: await _bytes(rutaCabina),
      cabinaSinFoto: primeraCabina != null && rutaCabina == null ? primeraCabina.nombre : null,
    );
  }

  Future<void> _descargar(BuildContext context, DatosAviso datos, _Imagenes img) async {
    try {
      final bytes = await generarAvisoPdf(
        datos,
        _tipo,
        logo: img.logo,
        fotoServicio: img.servicio,
        fotosServicios: img.servicios,
        fotoCabina: img.cabina,
      );
      await Printing.sharePdf(bytes: bytes, filename: 'cita-${slug(datos.servicio)}-${slug(datos.primerNombre)}.pdf');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo descargar el PDF: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final conVistaPrevia = ref.watch(avisoVistaPreviaProvider);
    return AlertDialog(
      title: const Text('Aviso al cliente'),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: FutureBuilder<(DatosAviso, _Imagenes)>(
          future: _todo,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
            }
            final (datos, img) = snap.data!;
            final mensaje = mensajeAviso(datos, _tipo);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<TipoAviso>(
                  showSelectedIcon: false,
                  segments: [for (final t in TipoAviso.values) ButtonSegment(value: t, label: Text(t.etiqueta))],
                  selected: {_tipo},
                  onSelectionChanged: (s) => setState(() => _tipo = s.first),
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: Tokens.accent.withValues(alpha: 0.3),
                    selectedForegroundColor: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Solo lleva la cita: no incluye precios ni pagos.',
                  style: context.metaStyle,
                ),
                if (img.cabinaSinFoto != null)
                  Text('La foto de ${img.cabinaSinFoto} aún no está cargada: el aviso sale sin ella.', style: context.metaStyle),
                const SizedBox(height: 8),
                SizedBox(
                  height: 440,
                  child: conVistaPrevia
                      ? PdfPreview(
                          key: ValueKey(_tipo),
                          build: (_) => generarAvisoPdf(
                            datos,
                            _tipo,
                            logo: img.logo,
                            fotoServicio: img.servicio,
                            fotosServicios: img.servicios,
                            fotoCabina: img.cabina,
                          ),
                          pdfFileName: 'cita-${slug(datos.servicio)}-${slug(datos.primerNombre)}.pdf',
                          canChangePageFormat: false,
                          canChangeOrientation: false,
                          canDebug: false,
                          onError: (context, error) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'No se pudo mostrar la vista previa en este navegador. Use "Descargar PDF": el aviso se genera igual.',
                                textAlign: TextAlign.center,
                                style: context.metaStyle,
                              ),
                            ),
                          ),
                        )
                      : const Center(child: Text('Vista previa del aviso')),
                ),
                const SizedBox(height: 12),
                Text('Mensaje para copiar', style: context.sectionTitle),
                const SizedBox(height: 6),
                AppCard(child: SelectableText(mensaje)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.copy),
                      label: const Text('Copiar mensaje'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: mensaje));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mensaje copiado')));
                        }
                      },
                    ),
                    // Descarga (web y escritorio) o abre el menú de compartir (tablet), sin pasar por la vista previa.
                    OutlinedButton.icon(
                      icon: const Icon(Icons.download),
                      label: const Text('Descargar PDF'),
                      onPressed: () => _descargar(context, datos, img),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
    );
  }
}
