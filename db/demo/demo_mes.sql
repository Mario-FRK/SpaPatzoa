-- demo/demo_mes.sql
-- OPCIONAL. Carga datos de DEMOSTRACIÓN del mes en curso (del día 1 a hoy, más unos días por delante)
-- para que Inicio y Reportes se vean con vida. NO es parte de la instalación: se corre aparte y
-- se quita con demo/limpiar_demo.sql.
--
-- Requisitos: scripts 01 a 08 corridos y al menos UNA administradora activa (perfiles).
-- Todo lo que crea queda marcado con la nota 'DEMO' para poder limpiarlo sin tocar datos reales.
--
-- Cómo funciona: arma reservas con guardar_reserva() (las mismas reglas que la app: lo que se empalma
-- se descarta solo), avanza sus estados con cambiar_estado_reserva() y registra cobros. Es repetible:
-- al volver a correrlo agrega más reservas (si no se quiere, limpiar antes).
-- Es determinista (misma semilla), así que dos corridas en una base vacía dan el mismo resultado.

do $$
declare
  c_zona   constant text := 'America/Mexico_City';
  v_admin  uuid;
  v_hoy    date := (now() at time zone c_zona)::date;
  v_ahora  timestamp := now() at time zone c_zona;
  v_dia    date;
  v_clientes uuid[];
  v_serv   uuid[];
  v_pareja uuid[];
  v_tz     uuid;
  v_cab    uuid[];
  v_mas    uuid[];
  v_meta   integer;
  v_hechas integer;
  v_intento integer;
  v_min    integer;
  v_inicio timestamptz;
  v_sid    uuid;
  v_rid    uuid;
  v_cli    uuid;
  v_r      double precision;
  v_total  integer;
  v_fin    timestamp;
  v_forma  public.forma_pago;
  v_formas public.forma_pago[] := array['efectivo', 'efectivo', 'tarjeta', 'transferencia']::public.forma_pago[];
  v_pasada boolean;
  i integer;
begin
  select id into v_admin from public.perfiles where rol = 'administrador' and activo order by creado_en limit 1;
  if v_admin is null then
    raise exception 'Primero crea y promueve a la administradora (ver db/README.md): la demo necesita una cuenta activa';
  end if;
  -- Las funciones de reserva piden una sesión: se actúa a nombre de la administradora, solo dentro de esta carga.
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  perform setseed(0.42);

  -- 14 clientes de demostración (teléfonos 555-010-00xx: rango ficticio).
  insert into public.clientes (id, nombre, telefono, correo, cumple_dia, cumple_mes, origen, notas, acepta_mensajes)
  select gen_random_uuid(), v.n, '55501000' || lpad(v.k::text, 2, '0'), '', v.d, v.m, v.o::public.origen_cliente, 'DEMO', v.k % 2 = 0
    from (values
      (1,'Lucía Hernández',12,3,'recomendacion'), (2,'Marco Aguilar',5,10,'redes'), (3,'Sofía Reyes',22,7,'local'),
      (4,'Javier Morales',9,12,'hotel'), (5,'Valeria Ortiz',30,1,'buscador'), (6,'Diego Castillo',17,5,'recomendacion'),
      (7,'Camila Navarro',3,9,'redes'), (8,'Andrés Salinas',25,2,'local'), (9,'Regina Torres',14,11,'recomendacion'),
      (10,'Emilio Vega',8,8,'hotel'), (11,'Paola Mendoza',19,4,'redes'), (12,'Ricardo Luna',1,6,'otro'),
      (13,'Fernanda Cruz',27,10,'recomendacion'), (14,'Héctor Paredes',11,3,'local')
    ) as v(k, n, d, m, o)
  on conflict (telefono) do nothing;
  select array_agg(id order by telefono) into v_clientes from public.clientes where notas = 'DEMO';

  select array_agg(id) into v_serv from public.servicios
   where activo and lugar = 'cabina' and personas_max = 1 and terapeutas = 1 and tipo_precio <> 'segun_valoracion';
  select array_agg(id) into v_pareja from public.servicios
   where activo and lugar = 'cabina' and personas_max = 2 and terapeutas = 2 and tipo_precio <> 'segun_valoracion';
  select id into v_tz from public.servicios where activo and lugar = 'temazcal' limit 1;
  select array_agg(id order by nombre) into v_cab from public.cabinas where activa;
  select array_agg(id order by nombre) into v_mas from public.personal where activo and tipo = 'masajista';

  for v_dia in select d::date from generate_series(date_trunc('month', v_hoy), v_hoy + 3, interval '1 day') d loop
    v_meta := 5 + floor(random() * 4)::int;
    v_hechas := 0;
    v_intento := 0;

    while v_hechas < v_meta and v_intento < 40 loop
      v_intento := v_intento + 1;
      v_min := 600 + 30 * floor(random() * 13)::int;     -- 10:00 a 16:00
      v_inicio := (v_dia + make_interval(mins => v_min)) at time zone c_zona;
      v_cli := v_clientes[1 + floor(random() * array_length(v_clientes, 1))::int];
      v_rid := gen_random_uuid();

      begin
        v_r := random();
        if v_r < 0.12 and v_pareja is not null then
          -- Masaje en pareja: dos personas y dos masajistas.
          perform public.guardar_reserva(jsonb_build_object('id', v_rid, 'cliente_id', v_cli, 'notas', 'DEMO', 'partidas', jsonb_build_array(
            jsonb_build_object('id', gen_random_uuid(), 'servicio_id', v_pareja[1 + floor(random() * array_length(v_pareja, 1))::int],
              'inicio', v_inicio, 'personas', 2,
              'cabina_ids', jsonb_build_array(v_cab[1 + floor(random() * array_length(v_cab, 1))::int]),
              'personal_ids', jsonb_build_array(v_mas[1 + floor(random() * array_length(v_mas, 1))::int], v_mas[1 + floor(random() * array_length(v_mas, 1))::int])))));
        elsif v_r < 0.30 then
          -- Visita encadenada: dos servicios seguidos en la misma cabina con la misma masajista.
          declare
            c uuid := v_cab[1 + floor(random() * array_length(v_cab, 1))::int];
            m uuid := v_mas[1 + floor(random() * array_length(v_mas, 1))::int];
            s1 uuid := v_serv[1 + floor(random() * array_length(v_serv, 1))::int];
            s2 uuid := v_serv[1 + floor(random() * array_length(v_serv, 1))::int];
            d1 integer;
          begin
            select duracion_min into d1 from public.servicios where id = s1;
            perform public.guardar_reserva(jsonb_build_object('id', v_rid, 'cliente_id', v_cli, 'notas', 'DEMO', 'partidas', jsonb_build_array(
              jsonb_build_object('id', gen_random_uuid(), 'servicio_id', s1, 'inicio', v_inicio, 'cabina_ids', jsonb_build_array(c), 'personal_ids', jsonb_build_array(m)),
              jsonb_build_object('id', gen_random_uuid(), 'servicio_id', s2, 'inicio', v_inicio + make_interval(mins => d1), 'cabina_ids', jsonb_build_array(c), 'personal_ids', jsonb_build_array(m)))));
          end;
        else
          perform public.guardar_reserva(jsonb_build_object('id', v_rid, 'cliente_id', v_cli, 'notas', 'DEMO', 'partidas', jsonb_build_array(
            jsonb_build_object('id', gen_random_uuid(), 'servicio_id', v_serv[1 + floor(random() * array_length(v_serv, 1))::int],
              'inicio', v_inicio,
              'cabina_ids', jsonb_build_array(v_cab[1 + floor(random() * array_length(v_cab, 1))::int]),
              'personal_ids', jsonb_build_array(v_mas[1 + floor(random() * array_length(v_mas, 1))::int])))));
        end if;
      exception when others then
        continue; -- se empalmó o no cabía: se descarta y se prueba otro hueco
      end;
      v_hechas := v_hechas + 1;

      -- Estado según el momento: lo que ya terminó se atiende (con algo de cancelaciones y ausencias).
      select max(p.inicio + make_interval(mins => p.duracion_min)) at time zone c_zona into v_fin
        from public.partidas p where p.reserva_id = v_rid;
      v_pasada := v_fin < v_ahora;
      v_r := random();
      if v_pasada then
        if v_r < 0.06 then
          perform public.cambiar_estado_reserva(v_rid, 'cancelada', 'Cambió de planes');
        elsif v_r < 0.11 then
          perform public.cambiar_estado_reserva(v_rid, 'no_asistio');
        else
          perform public.cambiar_estado_reserva(v_rid, 'confirmada');
          perform public.cambiar_estado_reserva(v_rid, 'llego');
          perform public.cambiar_estado_reserva(v_rid, 'en_servicio');
          perform public.cambiar_estado_reserva(v_rid, 'atendida');
          -- Cobro: la mayoría paga completo; algunas dejan solo anticipo; unas pocas deben todo.
          select coalesce(sum(precio_centavos), 0) into v_total from public.partidas where reserva_id = v_rid;
          v_forma := v_formas[1 + floor(random() * 4)::int];
          if v_total > 0 then
            v_r := random();
            if v_r < 0.78 then
              insert into public.movimientos (id, reserva_id, tipo, monto_centavos, forma, fecha, registrado_por, nota)
              values (gen_random_uuid(), v_rid, 'pago', v_total, v_forma, v_fin::timestamptz, v_admin, 'DEMO');
            elsif v_r < 0.92 then
              insert into public.movimientos (id, reserva_id, tipo, monto_centavos, forma, fecha, registrado_por, nota)
              values (gen_random_uuid(), v_rid, 'anticipo', (v_total / 200) * 100, v_forma, v_fin::timestamptz, v_admin, 'DEMO');
            end if;
          end if;
        end if;
      elsif v_r < 0.5 then
        perform public.cambiar_estado_reserva(v_rid, 'confirmada');
        -- Algunas ya dejaron anticipo.
        select coalesce(sum(precio_centavos), 0) into v_total from public.partidas where reserva_id = v_rid;
        if v_total >= 20000 and random() < 0.5 then
          insert into public.movimientos (id, reserva_id, tipo, monto_centavos, forma, fecha, registrado_por, nota)
          values (gen_random_uuid(), v_rid, 'anticipo', 10000, 'transferencia', now(), v_admin, 'DEMO');
        end if;
      end if;
    end loop;

    -- Temazcal comunitario los martes, jueves y sábados a las 15:00: varias reservas comparten la sesión.
    if v_tz is not null and extract(isodow from v_dia) in (2, 4, 6) then
      for i in 1..3 loop
        begin
          perform public.guardar_reserva(jsonb_build_object('id', gen_random_uuid(), 'cliente_id', v_clientes[1 + floor(random() * array_length(v_clientes, 1))::int],
            'notas', 'DEMO', 'partidas', jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'servicio_id', v_tz,
              'inicio', (v_dia + interval '15 hours') at time zone c_zona, 'personas', 1 + floor(random() * 3)::int,
              'cabina_ids', '[]'::jsonb, 'personal_ids', '[]'::jsonb))));
        exception when others then null;
        end;
      end loop;
    end if;
  end loop;

  -- Las sesiones de temazcal de días pasados también quedan atendidas.
  for v_rid in
    select r.id from public.reservas r join public.partidas p on p.reserva_id = r.id
     where r.notas = 'DEMO' and r.estado = 'programada' and p.lugar = 'temazcal'
       and (p.inicio at time zone c_zona) + interval '3 hours' < v_ahora
  loop
    perform public.cambiar_estado_reserva(v_rid, 'confirmada');
    perform public.cambiar_estado_reserva(v_rid, 'llego');
    perform public.cambiar_estado_reserva(v_rid, 'en_servicio');
    perform public.cambiar_estado_reserva(v_rid, 'atendida');
    select coalesce(sum(precio_centavos), 0) into v_total from public.partidas where reserva_id = v_rid;
    insert into public.movimientos (id, reserva_id, tipo, monto_centavos, forma, fecha, registrado_por, nota)
    values (gen_random_uuid(), v_rid, 'pago', v_total, 'efectivo', now(), v_admin, 'DEMO');
  end loop;

  -- Las reservas "programadas" de días ya pasados (cuando no entraron en lo anterior) se quedan sin cerrar: se atienden.
  raise notice 'Demo cargada: % reservas', (select count(*) from public.reservas where notas = 'DEMO');
end;
$$;
