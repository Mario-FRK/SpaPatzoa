import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/core/formato.dart';
import 'package:patzoa/core/router/app_router.dart';
import 'package:patzoa/features/servicios/imagenes.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';
import 'package:patzoa/main.dart';

void main() {
  group('nombres de archivo', () {
    test('slug quita acentos, símbolos y guiones sobrantes', () {
      expect(slug('Masaje con Bambú'), 'masaje-con-bambu');
      expect(slug('Zen (masaje para niños)'), 'zen-masaje-para-ninos');
      expect(slug('Piernas cansadas + Reflexología'), 'piernas-cansadas-reflexologia');
      expect(slug('  Corazón de Copal  '), 'corazon-de-copal');
    });

    test('ningún servicio del catálogo comparte nombre de archivo con otro', () {
      final slugs = serviciosIniciales().map((s) => slug(s.nombre)).toList();
      expect(slugs.toSet().length, slugs.length);
      expect(slugs.every((s) => s.isNotEmpty), isTrue);
    });

    test('rutaFoto encuentra la foto en cualquier extensión admitida y devuelve null si falta', () {
      final hay = {'assets/servicios/shiatsu.png', 'assets/servicios/masaje-con-bambu.jpg'};
      expect(rutaFoto(hay, CarpetaFotos.servicios, 'Shiatsu'), 'assets/servicios/shiatsu.png');
      expect(rutaFoto(hay, CarpetaFotos.servicios, 'Masaje con Bambú'), 'assets/servicios/masaje-con-bambu.jpg');
      expect(rutaFoto(hay, CarpetaFotos.servicios, 'Reflexología'), isNull);
      // La misma foto en la carpeta de cabinas no cuenta para un servicio.
      expect(rutaFoto(hay, CarpetaFotos.cabinas, 'Shiatsu'), isNull);
    });
  });

  test('cada servicio del catálogo inicial tiene su foto en assets/servicios', () {
    final faltan = <String>[];
    for (final s in serviciosIniciales()) {
      final hay = ['jpg', 'jpeg', 'png', 'webp'].any((e) => File('assets/servicios/${slug(s.nombre)}.$e').existsSync());
      if (!hay) faltan.add(s.nombre);
    }
    expect(faltan, isEmpty);
  });

  group('marcador', () {
    testWidgets('con ruta muestra la imagen y sin ruta el relleno', (t) async {
      // Se usa el logo como imagen de prueba: es un asset que siempre existe.
      await t.pumpWidget(const MaterialApp(
        home: SingleChildScrollView(
          child: SizedBox(
            width: 300,
            child: Column(children: [
              FotoOMarcador(ruta: 'assets/logo_recortado.png', icono: Icons.spa),
              FotoOMarcador(ruta: null, icono: Icons.face, pista: 'x.jpg'),
            ]),
          ),
        ),
      ));
      await t.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('x.jpg'), findsOneWidget);
    });

    testWidgets('una ruta que no existe cae al relleno sin romper la pantalla', (t) async {
      await t.pumpWidget(const MaterialApp(
        home: FotoOMarcador(ruta: 'assets/servicios/no-existe.jpg', icono: Icons.spa, pista: 'no-existe.jpg'),
      ));
      await t.pumpAndSettle();
      expect(find.text('no-existe.jpg'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('pantalla', () {
    testWidgets('con las 40 fotos cargadas no hay avisos de pendientes',
        (t) async {
      Future<void> entrar(String correo, String clave) async {
        t.view.physicalSize = const Size(1400, 1000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final c = ProviderContainer();
        addTearDown(c.dispose);
        await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
        await t.pumpAndSettle();
        await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), correo);
        await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), clave);
        await t.tap(find.text('Entrar'));
        await t.pumpAndSettle();
        c.read(routerProvider).go('/servicios');
        await t.pumpAndSettle();
      }

      await entrar('admin', '123');
      // Las 40 fotos del PDF ya están: no queda ningún aviso de pendientes.
      expect(find.textContaining('sin foto'), findsNothing);
      expect(find.text('Foto pendiente'), findsNothing);
    });

    testWidgets('recepción tampoco ve avisos de fotos pendientes', (t) async {
      t.view.physicalSize = const Size(1400, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: c, child: const PatzoaApp()));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Usuario'), 'recep');
      await t.enterText(find.widgetWithText(TextFormField, 'Contraseña'), '123');
      await t.tap(find.text('Entrar'));
      await t.pumpAndSettle();
      c.read(routerProvider).go('/servicios');
      await t.pumpAndSettle();
      expect(find.text('shiatsu.jpg'), findsNothing);
      expect(find.text('Foto pendiente'), findsNothing);
      expect(find.text('Shiatsu'), findsOneWidget);
    });
  });
}
