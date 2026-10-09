import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/fechas.dart';
import '../../core/texto_pdf.dart';
import 'negocio.dart';

/// Los dos avisos que recibe el cliente.
enum TipoAviso {
  confirmacion('Confirmación'),
  recordatorio('Recordatorio');

  const TipoAviso(this.etiqueta);
  final String etiqueta;
}

/// Un servicio de la visita que se suma al principal (reservas con varios servicios seguidos).
class LineaAviso {
  const LineaAviso({
    required this.servicio,
    required this.inicio,
    required this.duracionMin,
    required this.lugar,
    this.personas = 1,
  });

  final String servicio;
  final DateTime inicio;
  final int duracionMin;
  final String lugar;
  final int personas;

  String get hora => '${horaLocal(inicio)} horas';
}

/// Lo que lleva un aviso al cliente: SOLO la cita. A propósito no incluye precio, pagos ni
/// anticipos (eso es interno), ni notas del servicio ni avisos de salud: el aviso se manda por
/// WhatsApp o correo y lo puede leer cualquiera que vea el teléfono del cliente.
class DatosAviso {
  const DatosAviso({
    required this.cliente,
    required this.servicio,
    required this.inicio,
    required this.duracionMin,
    required this.lugar,
    this.personas = 1,
    this.adicionales = const [],
  });

  /// Nombre completo del cliente; el aviso usa solo el primero.
  final String cliente;
  final String servicio;
  final DateTime inicio;
  final int duracionMin;

  /// "Cabina 2", "Cabina 3 y Cabina 4" o "Temazcal".
  final String lugar;
  final int personas;

  /// Los demás servicios de la misma visita, en orden de hora. Vacío si es un solo servicio.
  final List<LineaAviso> adicionales;

  /// Todos los servicios de la visita, el principal primero.
  List<LineaAviso> get lineas => [
    LineaAviso(servicio: servicio, inicio: inicio, duracionMin: duracionMin, lugar: lugar, personas: personas),
    ...adicionales,
  ];

  String get primerNombre {
    final partes = cliente.trim().split(RegExp(r'\s+'));
    return partes.isEmpty || partes.first.isEmpty ? 'cliente' : partes.first;
  }

  /// "Viernes 9 de octubre de 2026".
  String get fechaLarga {
    final f = formatearFechaLarga(inicio);
    return '${f[0].toUpperCase()}${f.substring(1)}';
  }

  String get hora => '${horaLocal(inicio)} horas';

  String get detalleServicio => '$duracionMin minutos${personas > 1 ? ' · $personas personas' : ''}';
}

/// Texto del aviso, listo para pegar en WhatsApp. Trato de "usted", como pidió Mario.
String mensajeAviso(DatosAviso d, TipoAviso tipo) {
  final apertura = switch (tipo) {
    TipoAviso.confirmacion => 'Buen día, ${d.primerNombre}. Le confirmamos su cita en ${Negocio.nombre}:',
    TipoAviso.recordatorio => 'Buen día, ${d.primerNombre}. Le recordamos su próxima cita en ${Negocio.nombre}:',
  };
  // Un solo servicio: el formato de siempre. Varios: la fecha una vez y cada servicio con su hora.
  final detalle = d.adicionales.isEmpty
      ? '• ${d.servicio}${d.personas > 1 ? ' (${d.personas} personas)' : ''}\n'
            '• ${d.fechaLarga}, ${d.hora}\n'
            '• ${d.lugar}\n'
      : '• ${d.fechaLarga}\n${[
          for (final l in d.lineas)
            '• ${l.hora}: ${l.servicio}${l.personas > 1 ? ' (${l.personas} personas)' : ''} (${l.duracionMin} min) · ${l.lugar}\n',
        ].join()}';
  return '$apertura\n'
      '\n'
      '$detalle'
      '\n'
      'Nos encontramos en ${Negocio.direccion}. Teléfono: ${Negocio.telefono}.\n'
      '\n'
      '${Negocio.indicaciones}\n'
      '\n'
      '¡Lo esperamos!';
}

/// Arma el PDF del aviso (media carta, vertical) con el logo, la foto del servicio y la de la
/// cabina. Las fotos son opcionales: si alguna falta (las de cabinas están pendientes), el aviso
/// sale completo sin ella. Recibe todo ya reunido, igual que el recordatorio de MedicApp.
Future<Uint8List> generarAvisoPdf(
  DatosAviso d,
  TipoAviso tipo, {
  Uint8List? logo,
  Uint8List? fotoServicio,
  List<Uint8List?>? fotosServicios,
  Uint8List? fotoCabina,
  bool comprimir = true,
}) async {
  final doc = pw.Document(compress: comprimir, title: '${tipo.etiqueta} de cita', author: Negocio.nombre);
  final verde = PdfColor.fromHex('#047857');

  // Una imagen dañada no debe impedir el aviso: se omite.
  pw.ImageProvider? imagen(Uint8List? bytes) {
    if (bytes == null) return null;
    try {
      return pw.MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }

  final logoPdf = imagen(logo);
  final servicioPdf = imagen(fotoServicio);
  final cabinaPdf = imagen(fotoCabina);
  // Con varios servicios, una foto por cada uno (en el mismo orden que las líneas del aviso).
  final fotosPdf = [for (final b in fotosServicios ?? const <Uint8List?>[]) imagen(b)];

  pw.Widget texto(String t, {double tam = 12, bool negrita = false, PdfColor? color}) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3),
    child: pw.Text(
      textoPdf(t),
      style: pw.TextStyle(
        fontSize: tam,
        fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color ?? PdfColors.grey900,
      ),
    ),
  );

  pw.Widget dato(String etiqueta, String valor) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 8),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(textoPdf(etiqueta.toUpperCase()), style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, letterSpacing: 1)),
        pw.Text(textoPdf(valor), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      ],
    ),
  );

  final titulo = switch (tipo) {
    TipoAviso.confirmacion => 'Su cita está confirmada',
    TipoAviso.recordatorio => 'Le recordamos su cita',
  };

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.fromLTRB(30, 26, 30, 26),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Center(
            child: logoPdf != null
                ? pw.SizedBox(height: 58, child: pw.Image(logoPdf, fit: pw.BoxFit.contain))
                : pw.Text(Negocio.nombre, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: verde)),
          ),
          pw.SizedBox(height: 8),
          pw.Container(height: 3, color: verde),
          pw.SizedBox(height: 14),
          pw.Text(textoPdf(titulo), style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: verde)),
          pw.SizedBox(height: 4),
          texto('${d.primerNombre}, esperamos recibirle en ${Negocio.nombre}.', tam: 11),
          pw.SizedBox(height: 8),
          if (d.adicionales.isEmpty) ...[
            if (servicioPdf != null)
              pw.ClipRRect(
                horizontalRadius: 10,
                verticalRadius: 10,
                child: pw.Image(servicioPdf, fit: pw.BoxFit.cover, width: 359, height: 165),
              ),
            pw.SizedBox(height: 8),
            pw.Text(textoPdf(d.servicio), style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold)),
            texto(d.detalleServicio, tam: 10, color: PdfColors.grey700),
            pw.SizedBox(height: 8),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [dato('Fecha', d.fechaLarga), dato('Hora', d.hora), dato('Lugar', d.lugar)],
                  ),
                ),
                if (cabinaPdf != null)
                  pw.ClipRRect(
                    horizontalRadius: 8,
                    verticalRadius: 8,
                    child: pw.Image(cabinaPdf, fit: pw.BoxFit.cover, width: 120, height: 86),
                  ),
              ],
            ),
          ] else ...[
            // Varias fotos lado a lado, una por servicio.
            if (fotosPdf.any((f) => f != null))
              pw.Row(
                children: [
                  for (final f in fotosPdf)
                    if (f != null)
                      pw.Expanded(
                        child: pw.Padding(
                          padding: const pw.EdgeInsets.only(right: 4),
                          child: pw.ClipRRect(
                            horizontalRadius: 8,
                            verticalRadius: 8,
                            child: pw.Image(f, fit: pw.BoxFit.cover, height: 105),
                          ),
                        ),
                      ),
                ],
              ),
            pw.SizedBox(height: 10),
            dato('Fecha', d.fechaLarga),
            pw.Text('SU VISITA', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, letterSpacing: 1)),
            pw.SizedBox(height: 3),
            for (final l in d.lineas)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(
                      width: 78,
                      child: pw.Text(textoPdf(l.hora), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: verde)),
                    ),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            textoPdf('${l.servicio}${l.personas > 1 ? ' (${l.personas} personas)' : ''}'),
                            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                          ),
                          pw.Text(textoPdf('${l.duracionMin} minutos · ${l.lugar}'), style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (cabinaPdf != null)
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.ClipRRect(
                  horizontalRadius: 8,
                  verticalRadius: 8,
                  child: pw.Image(cabinaPdf, fit: pw.BoxFit.cover, width: 110, height: 70),
                ),
              ),
          ],
          pw.Spacer(),
          pw.Divider(color: PdfColors.grey400),
          texto(Negocio.direccion, tam: 9),
          texto('Teléfono: ${Negocio.telefono}', tam: 9),
          pw.SizedBox(height: 4),
          texto(Negocio.indicaciones, tam: 8, color: PdfColors.grey700),
        ],
      ),
    ),
  );

  return doc.save();
}
