-- 05_movimientos.sql
-- Se corre después de 04. Libro de cobros de cada reserva.
--
-- La app NO cobra: solo REGISTRA lo que el spa cobró por fuera (efectivo, terminal, transferencia).
-- El libro SOLO SE AGREGA: nada se edita ni se borra. Un error se corrige con una "anulación"
-- (movimiento de signo contrario) que deja el rastro de quién, cuándo y por qué.
-- Las reglas son las mismas de validarMovimiento() en la app.

create table public.movimientos (
  id            uuid primary key,
  reserva_id    uuid not null references public.reservas (id),
  tipo          public.tipo_movimiento not null,
  -- En centavos y CON SIGNO: positivo entra dinero (anticipo, pago); negativo sale (devolución)
  -- o cancela otro movimiento (anulación).
  monto_centavos integer not null check (monto_centavos <> 0),
  forma         public.forma_pago not null,
  fecha         timestamptz not null default now(),
  -- Quién lo capturó: lo pone la función con auth.uid().
  registrado_por uuid not null references public.perfiles (id),
  nota          text not null default '',
  anula_id      uuid references public.movimientos (id),
  constraint movimientos_anula_solo_anulacion check ((tipo = 'anulacion') = (anula_id is not null))
);
create index movimientos_reserva on public.movimientos (reserva_id);
create index movimientos_fecha   on public.movimientos (fecha);
-- Un movimiento solo se anula una vez.
create unique index movimientos_una_anulacion on public.movimientos (anula_id) where anula_id is not null;

create function public.tg_movimientos_solo_agregar()
returns trigger language plpgsql set search_path = ''
as $$
begin
  raise exception 'El libro de cobros solo se agrega: se corrige con una anulación, no se modifica ni se borra'
    using errcode = 'insufficient_privilege';
end;
$$;
create trigger movimientos_inmutable before update or delete on public.movimientos
  for each row execute function public.tg_movimientos_solo_agregar();
create trigger movimientos_sin_truncate before truncate on public.movimientos
  for each statement execute function public.tg_movimientos_solo_agregar();

-- "$1,100" / "$350.50" para los mensajes.
create function public.pesos(c integer) returns text
language sql immutable set search_path = ''
as $$
  select '$' || case when c % 100 = 0 then trim(to_char(c / 100, 'FM999,999,990'))
                     else trim(to_char(c / 100.0, 'FM999,999,990.00')) end
$$;

-- Registra un movimiento validando contra lo ya registrado de esa reserva.
-- Entrada: id (generado por la app), reserva, tipo, monto con signo, forma, nota, y a qué anula (si aplica).
create function public.registrar_movimiento(
  p_id uuid, p_reserva_id uuid, p_tipo public.tipo_movimiento, p_monto_centavos integer,
  p_forma public.forma_pago, p_nota text default '', p_anula_id uuid default null
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_total    integer;
  v_neto     integer;
  v_orig     public.movimientos;
begin
  if auth.uid() is null or not public.es_usuario_activo() then
    raise exception 'Sin permiso' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(70002);

  if not exists (select 1 from public.reservas where id = p_reserva_id) then
    perform public.regla('datos', 'La reserva no existe');
  end if;
  if exists (select 1 from public.movimientos where id = p_id) then
    perform public.regla('datos', 'Ese movimiento ya existe');
  end if;

  select coalesce(sum(precio_centavos), 0) into v_total from public.partidas where reserva_id = p_reserva_id;
  select coalesce(sum(monto_centavos), 0) into v_neto from public.movimientos where reserva_id = p_reserva_id;

  if p_tipo in ('anticipo', 'pago') then
    if p_monto_centavos <= 0 then perform public.regla('monto', 'El monto debe ser mayor a cero'); end if;
    -- No se cobra de más. Con total en cero (precio por cotizar) no hay tope todavía.
    if v_total > 0 and v_neto + p_monto_centavos > v_total then
      perform public.regla('monto', 'Excede el saldo: solo faltan ' || public.pesos(v_total - v_neto));
    end if;
  elsif p_tipo = 'devolucion' then
    if p_monto_centavos >= 0 then perform public.regla('monto', 'Una devolución lleva monto negativo'); end if;
    if length(btrim(coalesce(p_nota, ''))) = 0 then perform public.regla('nota', 'Escribe el motivo de la devolución'); end if;
    if -p_monto_centavos > v_neto then
      perform public.regla('monto', 'No se puede devolver más de lo recibido (' || public.pesos(v_neto) || ')');
    end if;
  else -- anulacion
    select * into v_orig from public.movimientos where id = p_anula_id and reserva_id = p_reserva_id;
    if not found then perform public.regla('anulacion', 'No se encontró el movimiento que se quiere anular'); end if;
    if v_orig.tipo not in ('anticipo', 'pago') then
      perform public.regla('anulacion', 'Solo se pueden anular anticipos y pagos');
    end if;
    if exists (select 1 from public.movimientos where anula_id = v_orig.id) then
      perform public.regla('anulacion', 'Ese movimiento ya fue anulado');
    end if;
    if p_monto_centavos <> -v_orig.monto_centavos then
      perform public.regla('monto', 'La anulación debe ser por el mismo monto');
    end if;
    if length(btrim(coalesce(p_nota, ''))) = 0 then perform public.regla('nota', 'Escribe el motivo de la anulación'); end if;
    -- Si ya se devolvió parte de ese dinero, anularlo dejaría el saldo en negativo.
    if v_neto + p_monto_centavos < 0 then
      perform public.regla('anulacion', 'Ya se devolvió parte de ese dinero: primero hay que revisar la devolución');
    end if;
  end if;

  insert into public.movimientos (id, reserva_id, tipo, monto_centavos, forma, registrado_por, nota, anula_id)
  values (p_id, p_reserva_id, p_tipo, p_monto_centavos, p_forma, auth.uid(), coalesce(btrim(p_nota), ''),
          case when p_tipo = 'anulacion' then p_anula_id end);
  return p_id;
end;
$$;

revoke execute on function public.registrar_movimiento(uuid, uuid, public.tipo_movimiento, integer, public.forma_pago, text, uuid) from public, anon;
grant  execute on function public.registrar_movimiento(uuid, uuid, public.tipo_movimiento, integer, public.forma_pago, text, uuid) to authenticated;
