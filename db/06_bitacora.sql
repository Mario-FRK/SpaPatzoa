-- 06_bitacora.sql
-- Se corre después de 05. Bitácora: quién hizo qué y cuándo.
--
-- Registra altas, cambios y bajas de las tablas importantes, con el NOMBRE de los campos que cambiaron,
-- nunca sus valores (una bitácora con el contenido duplicaría datos personales en otra tabla). Sirve
-- para responder "¿quién tocó esto?", no para reconstruir un valor anterior.
-- Solo se agrega: ni UPDATE, ni DELETE, ni TRUNCATE, para nadie.

create table public.bitacora (
  id                 bigint generated always as identity primary key,
  -- Nulo cuando el cambio viene del SQL Editor o de un proceso del servidor, no de una persona.
  usuario_id         uuid,
  accion             text not null check (accion in ('alta', 'cambio', 'baja')),
  tabla              text not null,
  registro_id        text,
  campos_modificados text[],
  en                 timestamptz not null default now()
);
create index bitacora_en       on public.bitacora (en desc);
create index bitacora_registro on public.bitacora (tabla, registro_id);

create function public.tg_bitacora_solo_agregar()
returns trigger language plpgsql set search_path = ''
as $$
begin
  raise exception 'La bitácora solo se agrega: no se modifica ni se borra' using errcode = 'insufficient_privilege';
end;
$$;
create trigger bitacora_inmutable before update or delete on public.bitacora
  for each row execute function public.tg_bitacora_solo_agregar();
create trigger bitacora_sin_truncate before truncate on public.bitacora
  for each statement execute function public.tg_bitacora_solo_agregar();

-- SECURITY DEFINER para poder escribir en la bitácora aunque quien hizo el cambio no tenga (ni deba
-- tener) permiso de escritura ahí: nadie escribe directo.
create function public.tg_auditar()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_nuevo jsonb;
  v_viejo jsonb;
  v_campos text[];
  v_id text;
begin
  if tg_op = 'DELETE' then
    v_viejo := to_jsonb(old);
    insert into public.bitacora (usuario_id, accion, tabla, registro_id)
    values (auth.uid(), 'baja', tg_table_name, v_viejo->>'id');
    return old;
  end if;
  v_nuevo := to_jsonb(new);
  if tg_op = 'INSERT' then
    insert into public.bitacora (usuario_id, accion, tabla, registro_id)
    values (auth.uid(), 'alta', tg_table_name, v_nuevo->>'id');
    return new;
  end if;
  v_viejo := to_jsonb(old);
  select array_agg(k order by k) into v_campos
    from jsonb_object_keys(v_nuevo) k
   where v_nuevo->k is distinct from v_viejo->k and k not in ('actualizado_en', 'busqueda');
  -- Un UPDATE que no cambia nada de fondo no deja rastro.
  if v_campos is not null then
    insert into public.bitacora (usuario_id, accion, tabla, registro_id, campos_modificados)
    values (auth.uid(), 'cambio', tg_table_name, v_nuevo->>'id', v_campos);
  end if;
  return new;
end;
$$;

create trigger audit_perfiles  after insert or update or delete on public.perfiles  for each row execute function public.tg_auditar();
create trigger audit_servicios after insert or update or delete on public.servicios for each row execute function public.tg_auditar();
create trigger audit_cabinas   after insert or update or delete on public.cabinas   for each row execute function public.tg_auditar();
create trigger audit_personal  after insert or update or delete on public.personal  for each row execute function public.tg_auditar();
create trigger audit_clientes  after insert or update or delete on public.clientes  for each row execute function public.tg_auditar();
create trigger audit_reservas  after insert or update or delete on public.reservas  for each row execute function public.tg_auditar();
create trigger audit_movimientos after insert on public.movimientos for each row execute function public.tg_auditar();
