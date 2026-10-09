import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/fechas.dart';
import '../../core/texto_pdf.dart';
import '../agenda/agenda_comun.dart';
import '../agenda/modelos_reserva.dart';
import '../avisos/negocio.dart';
import '../servicios/modelos_servicio.dart';

/// Un renglón del itinerario de una persona: un servicio que le toca dar.
class FilaItinerario {
  const FilaItinerario({
    required this.inicio,
    required this.fin,
    required this.servicio,
    required this.clientes,
    required this.lugar,
    required this.personas,
    required this.estado,
    this.con = '',
    this.esSesion = false,
    this.reservas = 1,
  });

  final DateTime inicio;
  final DateTime fin;
  final String servicio;

  /// Quién es el cliente; en una sesión grupal, los de todas las reservas.
  final String clientes;

  /// "Cabina 2", "Cabina 3 y Cabina 4" o "Temazcal".
  final String lugar;
  final int personas;
  final EstadoReserva estado;

  /// Con quién comparte el servicio (otra masajista), si lo hay.
  final String con;
  final bool esSesion;
  final int reservas;

  String get horas => '${horaLocal(inicio)}–${horaLocal(fin)}';
}

/// Los servicios que le tocan a [personalId] entre [desde] (incluido) y [hasta] (excluido), en
/// orden de hora. Solo cuenta lo vivo: las canceladas y las de "no asistió" no se le dan a nadie.
/// Una sesión grupal de temazcal sale como UN renglón con todos los clientes juntos.
///
/// Es interno: lleva el nombre del cliente y el servicio, pero nunca teléfono, precio ni pagos.
List<FilaItinerario> construirItinerario({
  required String personalId,
  required Iterable<Reserva> reservas,
  required Map<String, String> nombresClientes,
  required Map<String, String> nombresCabinas,
  required Map<String, String> nombresPersonal,
  required DateTime desde,
  required DateTime hasta,
}) {
  final suyas = [
    for (final r in reservas)
      if (r.estado.ocupa)
        for (final p in r.partidas)
          if (p.personalIds.contains(personalId) && !p.inicio.isBefore(desde) && p.inicio.isBefore(hasta)) (r, p),
  ];

  final filas = <FilaItinerario>[];
  for (final pieza in agruparPiezas(suyas)) {
    final p = pieza.partida;
    final otras = [for (final id in p.personalIds) if (id != personalId) nombresPersonal[id] ?? 'otra persona'];
    final lugar = p.lugar == Lugar.temazcal
        ? 'Temazcal'
        : [for (final id in p.cabinaIds) nombresCabinas[id] ?? 'Cabina'].join(' y ');
    final clientes = {for (final r in pieza.reservas) nombresClientes[r.clienteId] ?? 'Cliente'}.join(', ');
    filas.add(
      FilaItinerario(
        inicio: p.inicio,
        fin: p.fin,
        servicio: p.servicioNombre,
        clientes: clientes,
        lugar: lugar,
        personas: pieza.personas,
        estado: pieza.reservas.first.estado,
        con: otras.join(' y '),
        esSesion: pieza.esSesion,
        reservas: pieza.reservas.length,
      ),
    );
  }
  filas.sort((a, b) => a.inicio.compareTo(b.inicio));
  return filas;
}

/// Filas agrupadas por día (en orden), para dibujar o imprimir un encabezado por día.
Map<DateTime, List<FilaItinerario>> porDia(List<FilaItinerario> filas) {
  final mapa = <DateTime, List<FilaItinerario>>{};
  for (final f in filas) {
    mapa.putIfAbsent(inicioDelDia(f.inicio), () => []).add(f);
  }
  return mapa;
}

String _mayuscula(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Título del tramo: un día ("Viernes 9 de octubre de 2026") o una semana ("5 – 11 oct 2026").
String etiquetaTramo(DateTime desde, DateTime hastaExcluido) {
  final dias = hastaExcluido.difference(desde).inDays;
  if (dias <= 1) return _mayuscula(formatearFechaLarga(desde));
  return formatearSemana(desde);
}

/// El itinerario como texto, para pegar en WhatsApp o mandar a la persona.
String itinerarioTexto(String persona, List<FilaItinerario> filas, DateTime desde, DateTime hastaExcluido) {
  final b = StringBuffer('Itinerario de $persona\n${etiquetaTramo(desde, hastaExcluido)}\n');
  if (filas.isEmpty) {
    b.write('\nSin servicios asignados.');
    return b.toString();
  }
  final dias = porDia(filas);
  final variosDias = dias.length > 1 || hastaExcluido.difference(desde).inDays > 1;
  for (final e in dias.entries) {
    b.write('\n');
    if (variosDias) b.write('${_mayuscula(formatearFechaLarga(e.key))}\n');
    for (final f in e.value) {
      final partes = [
        f.servicio,
        f.esSesion ? '${f.personas} persona${f.personas == 1 ? '' : 's'}: ${f.clientes}' : f.clientes,
        f.lugar + (f.con.isEmpty ? '' : ' (con ${f.con})'),
      ];
      b.write('${f.horas}  ${partes.join(' · ')}\n');
    }
  }
  return b.toString().trimRight();
}

/// PDF del itinerario (carta, vertical), una tabla por día. Es un documento interno: sin foto,
/// sin teléfonos ni dinero. Recibe todo ya reunido.
Future<Uint8List> generarItinerarioPdf(
  String persona,
  List<FilaItinerario> filas,
  DateTime desde,
  DateTime hastaExcluido, {
  Uint8List? logo,
  bool comprimir = true,
}) async {
  final doc = pw.Document(compress: comprimir, title: 'Itinerario de $persona', author: Negocio.nombre);
  final verde = PdfColor.fromHex('#047857');

  pw.ImageProvider? imagen;
  if (logo != null) {
    try {
      imagen = pw.MemoryImage(logo);
    } catch (_) {}
  }

  pw.Widget celda(String t, {bool negrita = false, PdfColor? color}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    child: pw.Text(
      textoPdf(t),
      style: pw.TextStyle(fontSize: 9.5, fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal, color: color),
    ),
  );

  pw.Widget tabla(List<FilaItinerario> dia) => pw.Table(
    border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
    columnWidths: {
      0: const pw.FixedColumnWidth(62),
      1: const pw.FlexColumnWidth(2.4),
      2: const pw.FlexColumnWidth(2),
      3: const pw.FlexColumnWidth(1.5),
      4: const pw.FixedColumnWidth(34),
    },
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
        children: [
          celda('Hora', negrita: true),
          celda('Servicio', negrita: true),
          celda('Cliente', negrita: true),
          celda('Lugar', negrita: true),
          celda('Pers.', negrita: true),
        ],
      ),
      for (final f in dia)
        pw.TableRow(
          children: [
            celda(f.horas, negrita: true),
            celda(f.servicio),
            celda(f.esSesion ? '${f.clientes} (${f.reservas} reserva${f.reservas == 1 ? '' : 's'})' : f.clientes),
            celda(f.lugar + (f.con.isEmpty ? '' : '\ncon ${f.con}')),
            celda('${f.personas}'),
          ],
        ),
    ],
  );

  final dias = porDia(filas);
  final variosDias = hastaExcluido.difference(desde).inDays > 1;

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 32),
      header: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (imagen != null) ...[pw.SizedBox(height: 40, child: pw.Image(imagen, fit: pw.BoxFit.contain)), pw.SizedBox(width: 12)],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Itinerario', style: pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
                    pw.Text(textoPdf(persona), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: verde)),
                    pw.Text(textoPdf(etiquetaTramo(desde, hastaExcluido)), style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Container(height: 2, color: verde),
          pw.SizedBox(height: 12),
        ],
      ),
      build: (_) => [
        if (filas.isEmpty)
          pw.Text('Sin servicios asignados.', style: const pw.TextStyle(fontSize: 12))
        else
          for (final e in dias.entries) ...[
            if (variosDias)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 6, bottom: 4),
                child: pw.Text(
                  textoPdf(_mayuscula(formatearFechaLarga(e.key))),
                  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
                ),
              ),
            tabla(e.value),
            pw.SizedBox(height: 10),
          ],
      ],
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Uso interno · ${Negocio.nombre} · página ${ctx.pageNumber} de ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ),
    ),
  );

  return doc.save();
}
