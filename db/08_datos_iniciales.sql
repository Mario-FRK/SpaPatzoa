-- 08_datos_iniciales.sql
-- GENERADO por app/tool/generar_sql_catalogo.dart: no se edita a mano.
-- Se corre después de 07. Catálogo de Patzoa (Precios-Patzoa_2025_Esp.pdf), las 4 cabinas y el
-- personal de PRUEBA (nombres inventados: se cambian por el real desde la app).
-- Es seguro correrlo una sola vez; si se repite no duplica (on conflict do nothing).

insert into public.servicios (id, nombre, categoria, duracion_min, tipo_precio, precio_centavos,
  precio_zona_centavos, limpieza_min, personas_max, terapeutas, terapeutas_min, lugar, grupal,
  duracion_por_confirmar, notas) values
  (gen_random_uuid(), 'Shiatsu', 'masaje_individual', 30, 'fijo', 35000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Zen (masaje para niños)', 'masaje_individual', 40, 'fijo', 45000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Reflexología', 'masaje_individual', 35, 'fijo', 45000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Piernas cansadas', 'masaje_individual', 50, 'fijo', 50000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Piernas cansadas + Reflexología', 'masaje_individual', 55, 'fijo', 55000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Exprés Personalizado', 'masaje_individual', 35, 'fijo', 40000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Raíz de Madre (prenatal)', 'masaje_individual', 50, 'fijo', 60000, null, 10, 1, 1, 1, 'cabina', false, false, 'A partir del 4.º mes de embarazo; no se trabajan los pies.'),
  (gen_random_uuid(), 'Masaje Relajante', 'masaje_individual', 55, 'fijo', 60000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Descontracturante', 'masaje_individual', 70, 'fijo', 70000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje con Piedras Calientes', 'masaje_individual', 65, 'fijo', 65000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje con Piedras Frías', 'masaje_individual', 65, 'fijo', 65000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Tailandés', 'masaje_individual', 70, 'fijo', 70000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje con Bambú', 'masaje_individual', 60, 'fijo', 70000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Sueco', 'masaje_individual', 70, 'fijo', 70000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Renovación', 'masaje_individual', 70, 'fijo', 70000, null, 10, 1, 1, 1, 'cabina', false, false, 'Solo columna y músculos de espalda.'),
  (gen_random_uuid(), 'Terapia Quiropráctica', 'masaje_individual', 75, 'fijo', 75000, null, 10, 1, 1, 1, 'cabina', false, false, 'Solo columna y músculos de espalda.'),
  (gen_random_uuid(), 'Masaje Holístico', 'masaje_individual', 75, 'fijo', 75000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje de Pindas', 'masaje_individual', 70, 'fijo', 80000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Gotas de Lluvia', 'masaje_individual', 70, 'fijo', 80000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Tejido Profundo', 'masaje_individual', 80, 'fijo', 80000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Reductivo', 'masaje_individual', 60, 'fijo', 75000, 35000, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Masaje Californiano', 'masaje_individual', 85, 'fijo', 85000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Drenaje Linfático', 'masaje_individual', 90, 'fijo', 110000, 40000, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Danza 4 Manos', 'masaje_individual', 60, 'fijo', 110000, null, 10, 1, 2, 2, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Esencia en Pareja', 'masaje_pareja', 60, 'fijo', 110000, null, 10, 2, 2, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Encuentro de Energías', 'masaje_pareja', 70, 'fijo', 130000, null, 10, 2, 2, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Corazón Espejo', 'masaje_pareja', 80, 'fijo', 150000, null, 10, 2, 2, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Manos de Río', 'masaje_pareja', 80, 'fijo', 150000, null, 10, 2, 2, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Raíz y Cielo', 'dia_de_spa', 90, 'fijo', 95000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Eterna Armonía', 'dia_de_spa', 120, 'fijo', 130000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Corazón de Copal', 'dia_de_spa', 90, 'fijo', 95000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Flor de Patzoa', 'dia_de_spa', 85, 'fijo', 95000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Facial Básico', 'facial', 30, 'fijo', 35000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Facial Profundo', 'facial', 40, 'fijo', 50000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Facial Intensivo', 'facial', 60, 'fijo', 60000, null, 10, 1, 1, 1, 'cabina', false, false, ''),
  (gen_random_uuid(), 'Dermapen', 'facial', 40, 'fijo', 100000, null, 10, 1, 1, 1, 'cabina', false, true, ''),
  (gen_random_uuid(), 'Eliminación de verrugas y lunares', 'facial', 40, 'segun_valoracion', null, null, 10, 1, 1, 1, 'cabina', false, true, 'Incluye valoración, anestesia local y cotización previa al procedimiento.'),
  (gen_random_uuid(), 'Limpia Tradicional Mexicana', 'ritual', 40, 'fijo', 35000, null, 10, 1, 1, 1, 'cabina', false, true, ''),
  (gen_random_uuid(), 'Temazcal comunitario', 'ritual', 80, 'por_persona', 50000, null, 10, 10, 1, 1, 'temazcal', true, false, ''),
  (gen_random_uuid(), 'Temazcal privado', 'ritual', 80, 'fijo', 180000, null, 10, 3, 1, 1, 'temazcal', false, false, 'De 1 a 3 personas.')
on conflict do nothing;

insert into public.cabinas (id, nombre, notas) values
  (gen_random_uuid(), 'Cabina 1', 'Cabina doble'),
  (gen_random_uuid(), 'Cabina 2', 'Cabina doble'),
  (gen_random_uuid(), 'Cabina 3', 'Cabina doble'),
  (gen_random_uuid(), 'Cabina 4', 'Cabina doble')
on conflict do nothing;

insert into public.personal (id, nombre, tipo)
select gen_random_uuid(), v.nombre, v.tipo::public.tipo_personal from (values
  ('Ana Torres', 'masajista'),
  ('Beatriz Salgado', 'masajista'),
  ('Carmen Ruiz', 'masajista'),
  ('Daniela Ortega', 'masajista'),
  ('Elena Vargas', 'masajista'),
  ('Fernando Cuevas', 'temazcalero')
) as v(nombre, tipo)
where not exists (select 1 from public.personal p where p.nombre = v.nombre);
