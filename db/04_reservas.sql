-- 04_reservas.sql
-- Se corre después de 03. Reservas, sus partidas (un servicio cada una) y los empalmes.
--
-- CÓMO SE PROTEGE CONTRA EMPALMES (dos capas):
--   1. guardar_reserva() revisa TODO con las mismas reglas que el motor de la app (motor_reservas.dart)
--      y rechaza con un mensaje en español. Toma un candado global (una escritura de reservas a la vez):
--      en un spa con 4 cabinas esto no se nota y evita carreras entre dos recepciones.
--   2. La tabla `ocupaciones` tiene una restricción de EXCLUSIÓN: aunque alguien se saltara la función,
--      la base no deja que una cabina o una masajista queden en dos reservas a la vez.
--      (No cubre las sesiones grupales del temazcal: ahí varias reservas comparten espacio y
--      masajista a propósito, y esa regla —cupo de la sesión— la lleva solo la función.)
--
-- Las tablas NO se escriben directo desde la app (no habrá políticas de escritura en 07): se escribe
-- con guardar_reserva() y cambiar_estado_reserva(), que son atómicas: todo o nada.
--
-- Zona horaria del negocio: America/Mexico_City (Tepoztlán). Las horas se guardan en timestamptz.

create table public.reservas (
  id                 uuid primary key,
  cliente_id         uuid not null references public.clientes (id),
  estado             public.estado_reserva not null default 'programada',
  notas              text not null default '',
  motivo_cancelacion text not null default '',
  -- Quién la capturó. La función lo pone con auth.uid(): la app no decide a nombre de quién se guarda.
  creada_por         uuid references public.perfiles (id),
  creada_en          timestamptz not null default now(),
  actualizado_en     timestamptz not null default now(),
  constraint reservas_cancelada_con_motivo check (estado <> 'cancelada' or length(btrim(motivo_cancelacion)) > 0)
);
create index reservas_cliente on public.reservas (cliente_id);
create index reservas_estado  on public.reservas (estado);
create trigger reservas_actualizado before update on public.reservas
  for each row execute function public.tg_actualizado_en();

-- Una partida es una COPIA de lo que valía el servicio al reservar (nombre, duración, limpieza, precio...):
-- si el catálogo cambia después, lo ya reservado no se mueve ni se recalcula.
create table public.partidas (
  id                     uuid primary key,
  reserva_id             uuid not null references public.reservas (id) on delete cascade,
  servicio_id            uuid not null references public.servicios (id),
  servicio_nombre        text not null,
  inicio                 timestamptz not null,
  duracion_min           integer not null check (duracion_min > 0),
  limpieza_min           integer not null check (limpieza_min >= 0),
  lugar                  public.lugar_servicio not null,
  grupal                 boolean not null,
  capacidad              integer not null check (capacidad >= 1),
  terapeutas_requeridos  integer not null check (terapeutas_requeridos >= 1),
  terapeutas_min         integer not null check (terapeutas_min >= 1),
  -- Copia de cómo se cobraba, para recalcular el total si cambian las personas o las zonas.
  tipo_precio            public.tipo_precio not null,
  precio_base_centavos   integer check (precio_base_centavos >= 0),
  precio_zona_centavos   integer check (precio_zona_centavos >= 0),
  personas               integer not null default 1 check (personas >= 1),
  zonas                  integer check (zonas >= 1),
  -- Total de la partida en centavos. Cero si el precio es "según valoración".
  precio_centavos        integer not null check (precio_centavos >= 0),
  constraint partidas_personas_caben check (personas <= capacidad)
);
create index partidas_reserva on public.partidas (reserva_id);
create index partidas_inicio  on public.partidas (inicio);

create table public.partida_cabinas (
  partida_id uuid not null references public.partidas (id) on delete cascade,
  cabina_id  uuid not null references public.cabinas (id),
  primary key (partida_id, cabina_id)
);
create table public.partida_personal (
  partida_id  uuid not null references public.partidas (id) on delete cascade,
  personal_id uuid not null references public.personal (id),
  primary key (partida_id, personal_id)
);

-- Qué recurso (cabina o masajista) queda ocupado y cuándo. Se reconstruye entera en cada guardado.
create table public.ocupaciones (
  id           bigint generated always as identity primary key,
  partida_id   uuid not null references public.partidas (id) on delete cascade,
  reserva_id   uuid not null references public.reservas (id) on delete cascade,
  recurso_tipo text not null check (recurso_tipo in ('cabina', 'personal')),
  recurso_id   uuid not null,
  durante      tstzrange not null check (not isempty(durante)),
  grupal       boolean not null,
  -- Cancelada y "no asistió" liberan el hueco; el resto lo ocupa (la atendida también: ya ocurrió).
  activa       boolean not null default true
);
create index ocupaciones_reserva on public.ocupaciones (reserva_id);
alter table public.ocupaciones
  add constraint ocupaciones_sin_traslape
  exclude using gist (recurso_id with =, durante with &&) where (activa and not grupal);

-- Total de una partida. Misma cuenta que calcularPrecio() de la app.
create function public.calcular_precio(
  p_tipo public.tipo_precio, p_base integer, p_zona integer, p_personas integer, p_zonas integer
) returns integer
language sql immutable set search_path = ''
as $$
  select case
    when p_tipo = 'segun_valoracion' then 0
    when p_zonas is not null and p_zona is not null then p_zonas * p_zona
    when p_tipo = 'por_persona' then coalesce(p_base, 0) * p_personas
    else coalesce(p_base, 0)
  end
$$;

-- Hora local del negocio como texto "HH:MM" para los mensajes.
create function public.hm(t timestamptz) returns text
language sql immutable set search_path = ''
as $$ select to_char(t at time zone 'America/Mexico_City', 'HH24:MI') $$;

-- El horario del negocio, en UN solo lugar. Para cambiarlo se edita esta función y se vuelve a correr (no hace
-- falta tocar guardar_reserva). Minutos desde las 00:00; días ISO: 1 = lunes ... 7 = domingo.
create function public.horario_negocio()
returns table (abre_min integer, cierra_min integer, tolerancia_min integer, dias integer[])
language sql immutable set search_path = ''
as $$ select 10 * 60, 18 * 60, 20, array[1, 2, 3, 4, 5, 6, 7] $$;

-- Estados que ocupan cabina/masajista.
create function public.estado_ocupa(e public.estado_reserva) returns boolean
language sql immutable set search_path = ''
as $$ select e not in ('cancelada', 'no_asistio') $$;

-- Error de regla de negocio: el mensaje se muestra tal cual en la app; el hint dice de qué tipo es.
create function public.regla(p_tipo text, p_mensaje text) returns void
language plpgsql set search_path = ''
as $$ begin raise exception '%', p_mensaje using errcode = 'P0001', hint = p_tipo; end; $$;

-- ---- guardar_reserva -------------------------------------------------------------------------
-- Entrada (jsonb):
--   { "id": uuid, "cliente_id": uuid, "notas": text,
--     "partidas": [ { "id": uuid, "servicio_id": uuid, "inicio": "2026-10-12T10:00:00-06:00",
--                     "personas": 1, "zonas": null, "cabina_ids": [uuid], "personal_ids": [uuid] } ] }
-- Crea la reserva o, si el id ya existe, la edita. Para una partida NUEVA copia del catálogo
-- (nombre, duración, limpieza, precio) y calcula el total en el servidor; para una existente conserva
-- esa copia y solo acepta cambiar hora, personas, zonas, cabinas y masajistas. Las partidas que ya no
-- vienen en la lista se quitan. El estado NO se cambia aquí (ver cambiar_estado_reserva).
create function public.guardar_reserva(p jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  c_zona   constant text    := 'America/Mexico_City';
  c_abre   integer;   -- apertura, cierre y tolerancia salen de horario_negocio()
  c_cierra integer;
  c_toler  integer;
  c_dias   integer[];
  v_id       uuid := (p->>'id')::uuid;
  v_cliente  uuid := (p->>'cliente_id')::uuid;
  v_res      public.reservas;
  v_e        jsonb;
  v_pid      uuid;
  v_old      public.partidas;
  v_serv     public.servicios;
  v_personas integer;
  v_zonas    integer;
  v_ids      uuid[] := '{}';
  v_part     public.partidas;
  v_hermana  public.partidas;
  v_fin      timestamptz;
  v_finocup  timestamptz;
  v_hasta    timestamptz;
  v_ncab     integer;
  v_npers    integer;
  v_li       timestamp;
  v_lf       timestamp;
  v_exceso   integer;
  v_rid      uuid;
  v_texto    text;
  v_total    integer;
  v_otra     record;
begin
  if auth.uid() is null or not public.es_usuario_activo() then
    raise exception 'Sin permiso' using errcode = '42501';
  end if;
  if v_id is null or v_cliente is null then
    perform public.regla('datos', 'Faltan datos de la reserva');
  end if;
  if jsonb_typeof(p->'partidas') is distinct from 'array' or jsonb_array_length(p->'partidas') = 0 then
    perform public.regla('datos', 'La reserva necesita al menos un servicio');
  end if;
  if not exists (select 1 from public.clientes where id = v_cliente) then
    perform public.regla('datos', 'El cliente no existe');
  end if;

  perform pg_advisory_xact_lock(70001);
  select abre_min, cierra_min, tolerancia_min, dias into c_abre, c_cierra, c_toler, c_dias from public.horario_negocio();

  select * into v_res from public.reservas where id = v_id;
  if found then
    if v_res.estado in ('atendida', 'cancelada', 'no_asistio') then
      perform public.regla('estado_final', 'La reserva ya está ' || replace(v_res.estado::text, '_', ' ') || ' y no se modifica');
    end if;
    update public.reservas set cliente_id = v_cliente, notas = coalesce(p->>'notas', '') where id = v_id;
  else
    insert into public.reservas (id, cliente_id, notas, creada_por)
    values (v_id, v_cliente, coalesce(p->>'notas', ''), auth.uid());
  end if;

  -- Fase 1: partidas y sus cabinas / masajistas.
  for v_e in select * from jsonb_array_elements(p->'partidas') loop
    v_pid := (v_e->>'id')::uuid;
    v_personas := coalesce((v_e->>'personas')::integer, 1);
    v_zonas := nullif(v_e->>'zonas', '')::integer;
    v_ids := v_ids || v_pid;

    select * into v_old from public.partidas where id = v_pid;
    if found then
      if v_old.reserva_id <> v_id then
        perform public.regla('datos', 'Ese servicio pertenece a otra reserva');
      end if;
      update public.partidas set
        inicio = (v_e->>'inicio')::timestamptz,
        personas = v_personas,
        zonas = v_zonas,
        precio_centavos = public.calcular_precio(v_old.tipo_precio, v_old.precio_base_centavos, v_old.precio_zona_centavos, v_personas, v_zonas)
      where id = v_pid;
    else
      select * into v_serv from public.servicios where id = (v_e->>'servicio_id')::uuid;
      if not found or not v_serv.activo then
        perform public.regla('datos', 'El servicio no existe o está desactivado');
      end if;
      insert into public.partidas (
        id, reserva_id, servicio_id, servicio_nombre, inicio, duracion_min, limpieza_min, lugar, grupal,
        capacidad, terapeutas_requeridos, terapeutas_min, tipo_precio, precio_base_centavos,
        precio_zona_centavos, personas, zonas, precio_centavos
      ) values (
        v_pid, v_id, v_serv.id, v_serv.nombre, (v_e->>'inicio')::timestamptz, v_serv.duracion_min,
        v_serv.limpieza_min, v_serv.lugar, v_serv.grupal, v_serv.personas_max, v_serv.terapeutas,
        v_serv.terapeutas_min, v_serv.tipo_precio, v_serv.precio_centavos, v_serv.precio_zona_centavos,
        v_personas, v_zonas,
        public.calcular_precio(v_serv.tipo_precio, v_serv.precio_centavos, v_serv.precio_zona_centavos, v_personas, v_zonas)
      );
    end if;

    delete from public.partida_cabinas where partida_id = v_pid;
    insert into public.partida_cabinas (partida_id, cabina_id)
      select v_pid, x::uuid from jsonb_array_elements_text(coalesce(v_e->'cabina_ids', '[]'::jsonb)) x
      on conflict do nothing;
    delete from public.partida_personal where partida_id = v_pid;
    insert into public.partida_personal (partida_id, personal_id)
      select v_pid, x::uuid from jsonb_array_elements_text(coalesce(v_e->'personal_ids', '[]'::jsonb)) x
      on conflict do nothing;
  end loop;

  delete from public.partidas where reserva_id = v_id and id <> all (v_ids);
  delete from public.ocupaciones where reserva_id = v_id;

  -- Fase 2: reglas y ocupaciones, partida por partida.
  for v_part in select * from public.partidas where reserva_id = v_id order by inicio loop
    v_fin := v_part.inicio + make_interval(mins => v_part.duracion_min);
    v_finocup := v_fin + make_interval(mins => v_part.limpieza_min);
    select count(*) into v_ncab from public.partida_cabinas where partida_id = v_part.id;
    select count(*) into v_npers from public.partida_personal where partida_id = v_part.id;

    -- Cabinas: un servicio de cabina lleva 1 (o 2 si una pareja pide cabinas separadas); el temazcal, ninguna.
    if v_part.lugar = 'cabina' then
      if v_ncab = 0 then perform public.regla('sin_cabina', 'Falta elegir la cabina'); end if;
      if v_ncab > 2 then perform public.regla('cabinas_de_mas', 'Un servicio ocupa como máximo dos cabinas'); end if;
    elsif v_ncab > 0 then
      perform public.regla('cabinas_de_mas', 'El temazcal no usa cabinas');
    end if;

    if v_npers > v_part.terapeutas_requeridos then
      perform public.regla('masajistas_de_mas', v_part.servicio_nombre || ' lleva ' || v_part.terapeutas_requeridos
        || ' masajista' || case when v_part.terapeutas_requeridos = 1 then '' else 's' end);
    end if;

    -- El cliente es uno solo: sus servicios de una misma visita no se traslapan en el tiempo.
    for v_hermana in select * from public.partidas where reserva_id = v_id and id <> v_part.id loop
      if v_part.inicio < v_hermana.inicio + make_interval(mins => v_hermana.duracion_min)
         and v_hermana.inicio < v_fin then
        perform public.regla('cliente_ocupado', 'El cliente ya tiene ' || v_hermana.servicio_nombre || ' de '
          || public.hm(v_hermana.inicio) || ' a ' || public.hm(v_hermana.inicio + make_interval(mins => v_hermana.duracion_min))
          || ': no puede estar en dos servicios a la vez');
      end if;
    end loop;

    -- Horario (hora local, ver horario_negocio()): se permite terminar hasta la tolerancia
    -- después del cierre (la doble confirmación la pide la app; aquí solo se rechaza lo que pasa de eso).
    v_li := v_part.inicio at time zone c_zona;
    v_lf := v_fin at time zone c_zona;
    if not (extract(isodow from v_li)::integer = any (c_dias)) then
      perform public.regla('fuera_de_horario', 'El spa está cerrado ese día');
    elsif v_li::date <> v_lf::date or extract(hour from v_li) * 60 + extract(minute from v_li) < c_abre then
      perform public.regla('fuera_de_horario', 'Antes del horario de atención (abre a las 10:00)');
    else
      v_exceso := (extract(hour from v_lf) * 60 + extract(minute from v_lf))::integer - c_cierra;
      if v_exceso > c_toler then
        perform public.regla('fuera_de_horario', 'Terminaría a las ' || public.hm(v_fin) || ': se pasa ' || v_exceso
          || ' min del cierre (18:00) y solo se permiten ' || c_toler);
      end if;
    end if;

    -- Cabinas: la ocupación llega hasta el fin de la limpieza, salvo que el cliente siga en la MISMA cabina
    -- con otro servicio de la visita: entonces no hay limpieza entre los dos y la ocupación se recorta.
    for v_rid in select cabina_id from public.partida_cabinas where partida_id = v_part.id loop
      v_hasta := v_finocup;
      select min(h.inicio) into v_hasta
        from public.partidas h join public.partida_cabinas hc on hc.partida_id = h.id and hc.cabina_id = v_rid
       where h.reserva_id = v_id and h.id <> v_part.id and h.inicio >= v_fin and h.inicio < v_finocup;
      v_hasta := coalesce(v_hasta, v_finocup);

      select c.nombre as cabina, o.servicio_nombre, lower(oc.durante) as desde, upper(oc.durante) as hasta
        into v_otra
        from public.ocupaciones oc
        join public.partidas o on o.id = oc.partida_id
        join public.cabinas c on c.id = oc.recurso_id
       where oc.recurso_tipo = 'cabina' and oc.recurso_id = v_rid and oc.activa and oc.reserva_id <> v_id
         and oc.durante && tstzrange(v_part.inicio, v_hasta)
       limit 1;
      if found then
        perform public.regla('cabina_ocupada', v_otra.cabina || ' está ocupada de ' || public.hm(v_otra.desde) || ' a '
          || public.hm(v_otra.hasta) || ' (' || v_otra.servicio_nombre || ', con limpieza)');
      end if;
      insert into public.ocupaciones (partida_id, reserva_id, recurso_tipo, recurso_id, durante, grupal)
      values (v_part.id, v_id, 'cabina', v_rid, tstzrange(v_part.inicio, v_hasta), v_part.grupal);
    end loop;

    -- Masajistas: solo les cuenta el servicio, no la limpieza. Dos reservas de la MISMA sesión grupal
    -- (mismo servicio, misma hora de inicio) comparten a quien la dirige: no es choque.
    for v_rid in select personal_id from public.partida_personal where partida_id = v_part.id loop
      select pe.nombre as persona, o.servicio_nombre, lower(oc.durante) as desde, upper(oc.durante) as hasta
        into v_otra
        from public.ocupaciones oc
        join public.partidas o on o.id = oc.partida_id
        join public.personal pe on pe.id = oc.recurso_id
       where oc.recurso_tipo = 'personal' and oc.recurso_id = v_rid and oc.activa and oc.reserva_id <> v_id
         and oc.durante && tstzrange(v_part.inicio, v_fin)
         and not (o.grupal and v_part.grupal and o.servicio_id = v_part.servicio_id and o.inicio = v_part.inicio)
       limit 1;
      if found then
        perform public.regla('masajista_ocupada', v_otra.persona || ' ya tiene ' || v_otra.servicio_nombre || ' de '
          || public.hm(v_otra.desde) || ' a ' || public.hm(v_otra.hasta));
      end if;
      insert into public.ocupaciones (partida_id, reserva_id, recurso_tipo, recurso_id, durante, grupal)
      values (v_part.id, v_id, 'personal', v_rid, tstzrange(v_part.inicio, v_fin), v_part.grupal);
    end loop;

    -- Temazcal: un espacio con cupo. Solo se juntan las sesiones grupales del mismo servicio que EMPIEZAN
    -- a la misma hora; cualquier otro traslape es un choque.
    if v_part.lugar = 'temazcal' then
      v_total := v_part.personas;
      for v_otra in
        select o.servicio_nombre, o.inicio, o.personas, o.grupal, o.servicio_id,
               o.inicio + make_interval(mins => o.duracion_min + o.limpieza_min) as hasta
          from public.partidas o join public.reservas r on r.id = o.reserva_id
         where o.lugar = 'temazcal' and o.reserva_id <> v_id and public.estado_ocupa(r.estado)
           and tstzrange(v_part.inicio, v_finocup) && tstzrange(o.inicio, o.inicio + make_interval(mins => o.duracion_min + o.limpieza_min))
      loop
        if v_otra.grupal and v_part.grupal and v_otra.servicio_id = v_part.servicio_id and v_otra.inicio = v_part.inicio then
          v_total := v_total + v_otra.personas;
        else
          perform public.regla('temazcal_ocupado', 'El temazcal está ocupado de ' || public.hm(v_otra.inicio) || ' a '
            || public.hm(v_otra.hasta) || ' (' || v_otra.servicio_nombre || ', con limpieza)');
        end if;
      end loop;
      if v_total > v_part.capacidad then
        v_texto := case when v_part.capacidad - (v_total - v_part.personas) <= 0
          then 'La sesión de ' || public.hm(v_part.inicio) || ' ya está llena (' || v_part.capacidad || ' lugares)'
          else 'Solo quedan ' || (v_part.capacidad - (v_total - v_part.personas)) || ' lugar(es) en la sesión de ' || public.hm(v_part.inicio) end;
        perform public.regla('cupo_temazcal', v_texto);
      end if;
    end if;
  end loop;

  return v_id;
exception
  -- Respaldo de la restricción de exclusión (no debería llegar aquí: la función ya revisó antes).
  when exclusion_violation then
    raise exception 'Se empalma con otra reserva (cabina o masajista ocupada)' using errcode = 'P0001', hint = 'empalme';
end;
$$;

-- ---- cambiar_estado_reserva ------------------------------------------------------------------
-- Mismo ciclo de vida que la app: los estados finales no se editan, cancelar exige motivo.
create function public.cambiar_estado_reserva(p_id uuid, p_estado public.estado_reserva, p_motivo text default '')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_res public.reservas;
  v_ok  boolean;
begin
  if auth.uid() is null or not public.es_usuario_activo() then
    raise exception 'Sin permiso' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(70001);
  select * into v_res from public.reservas where id = p_id;
  if not found then perform public.regla('datos', 'La reserva no existe'); end if;

  if v_res.estado in ('atendida', 'cancelada', 'no_asistio') then
    perform public.regla('estado_final', 'La reserva ya está ' || replace(v_res.estado::text, '_', ' ') || ' y no se modifica');
  end if;
  v_ok := p_estado = v_res.estado or case v_res.estado
    when 'programada' then p_estado in ('confirmada', 'llego', 'en_servicio', 'cancelada', 'no_asistio')
    when 'confirmada' then p_estado in ('llego', 'en_servicio', 'cancelada', 'no_asistio')
    when 'llego'      then p_estado in ('en_servicio', 'cancelada', 'no_asistio')
    when 'en_servicio' then p_estado in ('atendida', 'cancelada')
    else false end;
  if not v_ok then
    perform public.regla('transicion', 'No se puede pasar de ' || replace(v_res.estado::text, '_', ' ') || ' a ' || replace(p_estado::text, '_', ' '));
  end if;
  if p_estado = 'cancelada' and length(btrim(coalesce(p_motivo, ''))) = 0 then
    perform public.regla('motivo', 'Para cancelar hay que escribir el motivo');
  end if;

  update public.reservas
     set estado = p_estado,
         motivo_cancelacion = case when p_estado = 'cancelada' then btrim(p_motivo) else motivo_cancelacion end
   where id = p_id;
  -- Cancelada y "no asistió" liberan cabinas y masajistas.
  update public.ocupaciones set activa = public.estado_ocupa(p_estado) where reserva_id = p_id;
end;
$$;

revoke execute on function public.guardar_reserva(jsonb) from public, anon;
revoke execute on function public.cambiar_estado_reserva(uuid, public.estado_reserva, text) from public, anon;
grant  execute on function public.guardar_reserva(jsonb) to authenticated;
grant  execute on function public.cambiar_estado_reserva(uuid, public.estado_reserva, text) to authenticated;
