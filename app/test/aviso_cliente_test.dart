import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/core/texto_pdf.dart';
import 'package:patzoa/features/avisos/aviso_cliente.dart';
import 'package:patzoa/features/avisos/aviso_dialogo.dart';
import 'package:patzoa/features/avisos/negocio.dart';
import 'package:patzoa/features/clientes/clientes.dart';
import 'package:patzoa/main.dart';

final _inicio = DateTime(2026, 10, 12, 10, 30); // lunes

DatosAviso _datos({int personas = 1, String lugar = 'Cabina 2', String cliente = 'Lucía Hernández'}) => DatosAviso(
  cliente: cliente,
  servicio: 'Masaje Relajante',
  inicio: _inicio,
  duracionMin: 55,
  lugar: lugar,
  personas: personas,
);

/// Texto legible de un PDF sin comprimir: junta las palabras que el PDF escribe una por una.
String textoDelPdf(Uint8List pdf) =>
    RegExp(r'\[\((.*?)\)\]TJ').allMatches(String.fromCharCodes(pdf)).map((m) => m.group(1)!).join(' ');

/// Palabras que NUNCA deben salir en un aviso al cliente: el dinero y lo clínico son internos.
const _prohibidas = ['\$', 'anticipo', 'saldo', 'precio', 'pagado', 'pago', 'cobro', 'embarazo', 'prenatal', 'alergia'];

void main() {
  group('mensaje (de usted, solo la cita)', () {
    test('la confirmación trae servicio, fecha, hora, lugar, dirección y teléfono', () {
      final m = mensajeAviso(_datos(), TipoAviso.confirmacion);
      expect(m, contains('Buen día, Lucía. Le confirmamos su cita en Patzoa'));
      expect(m, contains('Masaje Relajante'));
      expect(m, contains('Lunes 12 de octubre de 2026, 10:30 horas'));
      expect(m, contains('Cabina 2'));
      expect(m, contains(Negocio.direccion));
      expect(m, contains(Negocio.telefono));
      expect(m, contains('¡Lo esperamos!'));
    });

    test('el recordatorio cambia la apertura pero lleva la misma cita', () {
      final m = mensajeAviso(_datos(), TipoAviso.recordatorio);
      expect(m, contains('Le recordamos su próxima cita en Patzoa'));
      expect(m, isNot(contains('Le confirmamos')));
      expect(m, contains('Lunes 12 de octubre de 2026, 10:30 horas'));
    });

    test('trata de "usted": nunca de "tú"', () {
      for (final tipo in TipoAviso.values) {
        final m = mensajeAviso(_datos(), tipo).toLowerCase();
        for (final tu in [' tu ', ' tus ', ' te ', ' puedes', 'avísanos', 'esperamos verte', ' llegas']) {
          expect(m.contains(tu), isFalse, reason: '"$tu" en ${tipo.name}');
        }
        expect(m, contains('su cita'));
        expect(m, contains('le '));
      }
    });

    test('usa solo el primer nombre y no se rompe con un nombre vacío', () {
      expect(mensajeAviso(_datos(cliente: 'María del Carmen Pérez'), TipoAviso.confirmacion), contains('Buen día, María.'));
      expect(mensajeAviso(_datos(cliente: ''), TipoAviso.confirmacion), contains('Buen día, cliente.'));
      expect(mensajeAviso(_datos(cliente: '   '), TipoAviso.confirmacion), contains('Buen día, cliente.'));
    });

    test('dice cuántas personas cuando son más de una', () {
      expect(mensajeAviso(_datos(personas: 2), TipoAviso.confirmacion), contains('Masaje Relajante (2 personas)'));
      expect(mensajeAviso(_datos(), TipoAviso.confirmacion), isNot(contains('personas')));
    });

    test('para el temazcal el lugar es el temazcal, no una cabina', () {
      final m = mensajeAviso(_datos(lugar: 'Temazcal'), TipoAviso.confirmacion);
      expect(m, contains('• Temazcal'));
      expect(m, isNot(contains('Cabina')));
    });

    test('NUNCA incluye dinero ni nada clínico', () {
      for (final tipo in TipoAviso.values) {
        final m = mensajeAviso(_datos(personas: 2), tipo).toLowerCase();
        for (final palabra in _prohibidas) {
          expect(m.contains(palabra), isFalse, reason: '"$palabra" en ${tipo.name}');
        }
      }
    });
  });

  group('PDF', () {
    final logo = File('assets/logo_recortado.png').readAsBytesSync();
    final fotoServicio = File('assets/servicios/masaje-relajante.jpg').readAsBytesSync();
    // La foto de la cabina aún no existe; se usa otra imagen cualquiera para probar que cabe.
    final fotoCabina = File('assets/servicios/shiatsu.jpg').readAsBytesSync();

    test('sin ninguna foto el aviso se genera completo', () async {
      final pdf = await generarAvisoPdf(_datos(), TipoAviso.confirmacion, comprimir: false);
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      final t = textoDelPdf(pdf);
      expect(t, contains('Su cita está confirmada'));
      expect(t, contains('Lucía, esperamos recibirle en Patzoa'));
      expect(t, contains('Masaje Relajante'));
      expect(t, contains('55 minutos'));
      expect(t, contains('Lunes 12 de octubre de 2026'));
      expect(t, contains('10:30 horas'));
      expect(t, contains('Cabina 2'));
      expect(t, contains('Calle Netzahualcóyotl #8'));
      expect(t, contains('777 341 3529'));
    });

    test('con logo, foto del servicio y foto de la cabina es un PDF más grande y válido', () async {
      final solo = await generarAvisoPdf(_datos(), TipoAviso.confirmacion);
      final completo = await generarAvisoPdf(
        _datos(),
        TipoAviso.confirmacion,
        logo: logo,
        fotoServicio: fotoServicio,
        fotoCabina: fotoCabina,
      );
      expect(String.fromCharCodes(completo.take(4)), '%PDF');
      expect(completo.length, greaterThan(solo.length + 20000)); // las fotos pesan
    });

    test('una imagen dañada no impide el aviso: se omite', () async {
      final pdf = await generarAvisoPdf(
        _datos(),
        TipoAviso.recordatorio,
        logo: Uint8List.fromList([1, 2, 3, 4]),
        fotoServicio: Uint8List.fromList([9, 9, 9]),
        fotoCabina: Uint8List(0),
      );
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    });

    test('el título cambia entre confirmación y recordatorio', () async {
      final c = textoDelPdf(await generarAvisoPdf(_datos(), TipoAviso.confirmacion, comprimir: false));
      final r = textoDelPdf(await generarAvisoPdf(_datos(), TipoAviso.recordatorio, comprimir: false));
      expect(c, contains('Su cita está confirmada'));
      expect(r, contains('Le recordamos su cita'));
      expect(c, isNot(contains('Le recordamos su cita')));
      expect(r, isNot(contains('confirmada')));
    });

    test('NUNCA incluye dinero ni nada clínico', () async {
      for (final tipo in TipoAviso.values) {
        final t = textoDelPdf(await generarAvisoPdf(_datos(personas: 2), tipo, comprimir: false, logo: logo)).toLowerCase();
        expect(t, isNotEmpty); // si la extracción fallara, esta prueba pasaría sin revisar nada
        for (final palabra in _prohibidas) {
          expect(t.contains(palabra), isFalse, reason: '"$palabra" en ${tipo.name}');
        }
      }
    });

    test('los caracteres que una fuente de PDF no dibuja se cambian en vez de salir rotos', () {
      expect(textoPdf('Hola – “mundo” … •'), 'Hola - "mundo" ... *');
      expect(textoPdf('Años y acentos: áéíóú ü ñ'), 'Años y acentos: áéíóú ü ñ');
      expect(textoPdf('emoji 😀'), 'emoji ?');
    });
  });

  group('pantalla', () {
    final hoy = DateTime(2026, 10, 12, 9);

    Future<ProviderContainer> abrir(WidgetTester t, {String usuario = 'recep'}) async {
      t.view.physicalSize = const Size(1500, 1300);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final c = ProviderContainer(overrides: [
        ahoraProvider.overrideWithValue(hoy),
        clientesRepositoryProvider.overrideWithValue(ClientesRepositoryFalso(clientesDemo(hoy))),
        // El visor de PDF depende de un plugin nativo y anima sin parar: en pruebas se apaga.
        avisoVistaPreviaProvider.overrideWithValue(false),
      ]);
      addTearDown(c.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), usuario);
      await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
      await t.tap(find.text('Entrar'));
      await t.pumpAndSettle();
      c.read(routerProvider).go('/agenda');
      await t.pumpAndSettle();
      return c;
    }

    testWidgets('desde el detalle se abre el aviso con el mensaje de confirmación', (t) async {
      await abrir(t);
      await t.tap(find.text('Masaje Relajante'));
      await t.pumpAndSettle();
      await t.tap(find.text('Aviso al cliente'));
      await t.pumpAndSettle();
      expect(find.text('Solo lleva la cita: no incluye precios ni pagos.'), findsOneWidget);
      // El PDF se puede bajar o compartir aunque la vista previa no se pueda dibujar.
      expect(find.text('Descargar PDF'), findsOneWidget);
      expect(find.text('Copiar mensaje'), findsOneWidget);
      expect(find.textContaining('Buen día, Lucía. Le confirmamos su cita en Patzoa'), findsOneWidget);
      expect(find.descendant(of: find.byType(AlertDialog).last, matching: find.textContaining('Cabina 1')), findsWidgets);
      // Aunque la reserva tiene un anticipo, el aviso no habla de dinero. Se busca solo dentro del aviso:
      // el detalle de la reserva queda debajo, con su sección de pago.
      final aviso = find.byType(AlertDialog).last;
      expect(find.descendant(of: aviso, matching: find.textContaining('Anticipo')), findsNothing);
      expect(find.descendant(of: aviso, matching: find.textContaining('Recibido')), findsNothing);
      expect(find.descendant(of: aviso, matching: find.textContaining('\$')), findsNothing);
    });

    testWidgets('cambiar a recordatorio cambia el mensaje', (t) async {
      await abrir(t);
      await t.tap(find.text('Masaje Relajante'));
      await t.pumpAndSettle();
      await t.tap(find.text('Aviso al cliente'));
      await t.pumpAndSettle();
      await t.tap(find.text('Recordatorio'));
      await t.pumpAndSettle();
      expect(find.textContaining('Le recordamos su próxima cita en Patzoa'), findsOneWidget);
      expect(find.textContaining('Le confirmamos'), findsNothing);
    });

    testWidgets('avisa que la foto de la cabina falta y copia el mensaje al portapapeles', (t) async {
      await abrir(t);
      String? copiado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copiado = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await t.tap(find.text('Masaje Relajante'));
      await t.pumpAndSettle();
      await t.tap(find.text('Aviso al cliente'));
      await t.pumpAndSettle();
      expect(find.text('La foto de Cabina 1 aún no está cargada: el aviso sale sin ella.'), findsOneWidget);

      await t.tap(find.text('Copiar mensaje'));
      await t.pumpAndSettle();
      expect(copiado, contains('Le confirmamos su cita en Patzoa'));
      expect(copiado, contains('Masaje Relajante'));
      expect(find.text('Mensaje copiado'), findsOneWidget);
    });

    testWidgets('una reserva cancelada ya no ofrece aviso', (t) async {
      final c = await abrir(t);
      await t.tap(find.text('Facial Profundo'));
      await t.pumpAndSettle();
      expect(find.text('Aviso al cliente'), findsOneWidget); // viva: sí lo ofrece
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'Cambió de planes');
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar reserva'));
      await t.pumpAndSettle();
      expect(find.text('Cancelada'), findsWidgets);
      expect(find.text('Aviso al cliente'), findsNothing); // cancelada: ya no hay cita que avisar
      expect(c, isNotNull);
    });
  });
}
