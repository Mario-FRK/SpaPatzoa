// Genera ../db/08_datos_iniciales.sql a partir del catálogo de la app, para que la base y la app
// digan exactamente lo mismo. Usa flutter_test porque los repositorios importan Flutter.
// Uso (desde app/):  flutter test tool/generar_sql_catalogo.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:patzoa/features/cabinas/cabinas.dart';
import 'package:patzoa/features/masajistas/personal.dart';
import 'package:patzoa/features/servicios/servicios_iniciales.dart';

String q(String s) => "'${s.replaceAll("'", "''")}'";
String snake(String s) => s.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');
String n(int? v) => v == null ? 'null' : '$v';

void main() {
  test('genera db/08_datos_iniciales.sql', () {
  final b = StringBuffer()
    ..writeln('-- 08_datos_iniciales.sql')
    ..writeln('-- GENERADO por app/tool/generar_sql_catalogo.dart: no se edita a mano.')
    ..writeln('-- Se corre después de 07. Catálogo de Patzoa (Precios-Patzoa_2025_Esp.pdf), las 4 cabinas y el')
    ..writeln('-- personal de PRUEBA (nombres inventados: se cambian por el real desde la app).')
    ..writeln('-- Es seguro correrlo una sola vez; si se repite no duplica (on conflict do nothing).')
    ..writeln()
    ..writeln('insert into public.servicios (id, nombre, categoria, duracion_min, tipo_precio, precio_centavos,')
    ..writeln('  precio_zona_centavos, limpieza_min, personas_max, terapeutas, terapeutas_min, lugar, grupal,')
    ..writeln('  duracion_por_confirmar, notas) values');
  final ss = serviciosIniciales();
  for (var i = 0; i < ss.length; i++) {
    final s = ss[i];
    b.writeln(
      "  (gen_random_uuid(), ${q(s.nombre)}, '${snake(s.categoria.name)}', ${s.duracionMin}, '${snake(s.tipoPrecio.name)}', "
      '${n(s.precioCentavos)}, ${n(s.precioZonaCentavos)}, ${s.limpiezaMin}, ${s.personasMax}, ${s.terapeutas}, '
      "${s.terapeutasMin}, '${s.lugar.name}', ${s.grupal}, ${s.duracionPorConfirmar}, ${q(s.notas)})${i == ss.length - 1 ? '' : ','}",
    );
  }
  b
    ..writeln('on conflict do nothing;')
    ..writeln()
    ..writeln('insert into public.cabinas (id, nombre, notas) values');
  final cs = cabinasIniciales();
  for (var i = 0; i < cs.length; i++) {
    b.writeln("  (gen_random_uuid(), ${q(cs[i].nombre)}, ${q(cs[i].notas)})${i == cs.length - 1 ? '' : ','}");
  }
  b
    ..writeln('on conflict do nothing;')
    ..writeln()
    ..writeln('insert into public.personal (id, nombre, tipo)')
    ..writeln('select gen_random_uuid(), v.nombre, v.tipo::public.tipo_personal from (values');
  final ps = personalInicial();
  for (var i = 0; i < ps.length; i++) {
    b.writeln("  (${q(ps[i].nombre)}, '${ps[i].tipo.name}')${i == ps.length - 1 ? '' : ','}");
  }
  b.writeln(') as v(nombre, tipo)');
  b.writeln('where not exists (select 1 from public.personal p where p.nombre = v.nombre);');
  File('../db/08_datos_iniciales.sql').writeAsStringSync(b.toString());
  });
}
