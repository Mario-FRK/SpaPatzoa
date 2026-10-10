-- 03_clientes.sql
-- Se corre después de 02. Clientes del spa.
--
-- NO es un expediente: nada de datos médicos. Se guarda lo mínimo útil para atender y dar seguimiento.
-- No se borra: se archiva (`activo`), porque sus reservas pasadas la referencian.

create table public.clientes (
  id              uuid primary key,
  nombre          text not null check (length(btrim(nombre)) > 0),
  -- Solo dígitos, entre 10 (número mexicano) y 15 (turistas con código de país). Es la llave para no duplicar.
  telefono        text not null check (telefono ~ '^[0-9]{10,15}$'),
  correo          text not null default '',
  -- Cumpleaños SIN año: basta para felicitar y es un dato menos que cuidar.
  cumple_dia      smallint check (cumple_dia between 1 and 31),
  cumple_mes      smallint check (cumple_mes between 1 and 12),
  origen          public.origen_cliente,
  notas           text not null default '',
  -- Si autorizó recibir mensajes. Por omisión no: lo marca recepción cuando la persona lo acepta.
  acepta_mensajes boolean not null default false,
  activo          boolean not null default true,
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now(),
  -- Texto de búsqueda sin acentos ni mayúsculas, que la base mantiene sola.
  busqueda        text generated always as (lower(public.f_unaccent(nombre || ' ' || telefono || ' ' || correo))) stored,
  constraint clientes_cumple_completo check ((cumple_dia is null) = (cumple_mes is null)),
  -- Día válido para el mes (31 de febrero no existe). 2000 es bisiesto: acepta el 29 de febrero.
  constraint clientes_cumple_valido check (
    cumple_dia is null or make_date(2000, cumple_mes, 1) + (cumple_dia - 1) < make_date(2000, cumple_mes, 1) + interval '1 month'
  )
);

-- Un teléfono = un cliente (la app avisa "ya está registrado a nombre de ...").
create unique index clientes_telefono_unico on public.clientes (telefono);
create index clientes_busqueda_trgm on public.clientes using gin (busqueda extensions.gin_trgm_ops);
create index clientes_cumple on public.clientes (cumple_mes, cumple_dia) where activo and cumple_dia is not null;

create trigger clientes_actualizado before update on public.clientes
  for each row execute function public.tg_actualizado_en();
