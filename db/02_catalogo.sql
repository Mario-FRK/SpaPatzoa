-- 02_catalogo.sql
-- Se corre después de 01. Usuarios (perfiles), servicios, cabinas y personal.
--
-- Un solo negocio y una sola sucursal: no hay negocio_id.
-- Nada de esto se borra: se desactiva (`activo`), porque las reservas pasadas lo referencian.
-- Los ids los genera la app (uuid v7), igual que en los repositorios falsos.

-- ---- perfiles --------------------------------------------------------------------------------
-- Un perfil por cuenta de acceso (auth.users). Lo crea el administrador desde la pantalla de
-- usuarios (por una función de servidor, porque crear cuentas exige la llave de servicio, que NO
-- puede estar en la app). La primera administradora se promueve a mano: ver el README.
create table public.perfiles (
  id             uuid primary key references auth.users (id) on delete cascade,
  nombre         text not null check (length(btrim(nombre)) > 0),
  -- Copia del correo de acceso, solo para mostrarlo en la pantalla de usuarios (la app no puede leer auth.users).
  correo         text not null default '',
  rol            public.rol_usuario not null,
  activo         boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);
create trigger perfiles_actualizado before update on public.perfiles
  for each row execute function public.tg_actualizado_en();

-- Funciones de acceso. SECURITY DEFINER para que las políticas puedan leer perfiles sin
-- recursión infinita (una política de perfiles que consulta perfiles).
create function public.es_usuario_activo()
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.perfiles where id = auth.uid() and activo) $$;

create function public.es_administrador()
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.perfiles where id = auth.uid() and activo and rol = 'administrador') $$;

-- Siempre debe quedar al menos una administradora activa: sin ella nadie podría administrar usuarios.
create function public.tg_perfiles_una_admin()
returns trigger language plpgsql set search_path = ''
as $$
declare
  quedan integer;
begin
  -- Solo importa cuando ESTA fila deja de ser administradora activa (baja, cambio de rol o desactivación).
  if old.rol = 'administrador' and old.activo
     and (tg_op = 'DELETE' or new.rol <> 'administrador' or not new.activo) then
    select count(*) into quedan from public.perfiles
     where rol = 'administrador' and activo and id <> old.id;
    if quedan = 0 then
      raise exception 'Debe quedar al menos un administrador activo';
    end if;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;
create trigger perfiles_una_admin before update or delete on public.perfiles
  for each row execute function public.tg_perfiles_una_admin();

-- ---- servicios -------------------------------------------------------------------------------
create table public.servicios (
  id                     uuid primary key,
  nombre                 text not null check (length(btrim(nombre)) > 0),
  categoria              public.categoria_servicio not null,
  duracion_min           integer not null check (duracion_min > 0),
  tipo_precio            public.tipo_precio not null,
  -- Dinero SIEMPRE en centavos enteros. Nulo solo si el precio es "según valoración".
  precio_centavos        integer check (precio_centavos >= 0),
  precio_zona_centavos   integer check (precio_zona_centavos >= 0),
  -- Minutos que la cabina queda ocupada tras el servicio (no cuenta para la masajista).
  limpieza_min           integer not null default 10 check (limpieza_min >= 0),
  personas_max           integer not null default 1 check (personas_max >= 1),
  terapeutas             integer not null default 1 check (terapeutas >= 1),
  terapeutas_min         integer not null default 1 check (terapeutas_min >= 1),
  lugar                  public.lugar_servicio not null default 'cabina',
  -- Sesión compartida (temazcal comunitario): varias reservas entran juntas hasta llenar personas_max.
  grupal                 boolean not null default false,
  duracion_por_confirmar boolean not null default false,
  notas                  text not null default '',
  activo                 boolean not null default true,
  creado_en              timestamptz not null default now(),
  actualizado_en         timestamptz not null default now(),
  constraint servicios_precio_segun_tipo check (tipo_precio = 'segun_valoracion' or precio_centavos is not null),
  constraint servicios_terapeutas_min check (terapeutas_min <= terapeutas)
);
create unique index servicios_nombre_unico on public.servicios (lower(public.f_unaccent(btrim(nombre))));
create trigger servicios_actualizado before update on public.servicios
  for each row execute function public.tg_actualizado_en();

-- ---- cabinas ---------------------------------------------------------------------------------
create table public.cabinas (
  id             uuid primary key,
  nombre         text not null check (length(btrim(nombre)) > 0),
  notas          text not null default '',
  activa         boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);
create unique index cabinas_nombre_unico on public.cabinas (lower(public.f_unaccent(btrim(nombre))));
create trigger cabinas_actualizado before update on public.cabinas
  for each row execute function public.tg_actualizado_en();

-- ---- personal --------------------------------------------------------------------------------
-- Masajistas y temazcaleros. NO son usuarios de la app: solo alguien a quien se asignan reservas.
create table public.personal (
  id             uuid primary key,
  nombre         text not null check (length(btrim(nombre)) > 0),
  tipo           public.tipo_personal not null default 'masajista',
  notas          text not null default '',
  activo         boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);
create trigger personal_actualizado before update on public.personal
  for each row execute function public.tg_actualizado_en();
