-- 01_tipos_y_utilidades.sql
-- Se corre PRIMERO. No crea tablas: solo extensiones, tipos y funciones que usan todas.
--
-- Por qué enums y no CHECK: estos conjuntos son estables y el enum evita guardar texto mal escrito.
-- Los valores van en snake_case sin acentos; las etiquetas bonitas viven en la app.

-- Las extensiones viven en el esquema "extensions" de Supabase.
create extension if not exists btree_gist with schema extensions;
create extension if not exists unaccent   with schema extensions;
create extension if not exists pg_trgm    with schema extensions;

create type public.rol_usuario as enum ('administrador', 'recepcionista');

create type public.categoria_servicio as enum (
  'masaje_individual', 'masaje_pareja', 'dia_de_spa', 'facial', 'ritual'
);

create type public.tipo_precio as enum ('fijo', 'por_persona', 'segun_valoracion');
create type public.lugar_servicio as enum ('cabina', 'temazcal');
create type public.tipo_personal as enum ('masajista', 'temazcalero');

create type public.origen_cliente as enum ('recomendacion', 'redes', 'buscador', 'local', 'hotel', 'otro');

create type public.estado_reserva as enum (
  'programada', 'confirmada', 'llego', 'en_servicio', 'atendida', 'cancelada', 'no_asistio'
);

create type public.tipo_movimiento as enum ('anticipo', 'pago', 'devolucion', 'anulacion');
create type public.forma_pago as enum ('efectivo', 'tarjeta', 'transferencia', 'otro');

-- Mantiene actualizado_en sin depender de que la app se acuerde.
create function public.tg_actualizado_en()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.actualizado_en := now();
  return new;
end;
$$;

-- unaccent() viene marcada STABLE y una columna calculada exige IMMUTABLE. Esta envoltura fija el
-- diccionario por nombre completo (determinista), por eso es legítimo declararla inmutable.
create function public.f_unaccent(texto text)
returns text
language sql
immutable
parallel safe
strict
set search_path = ''
as $$
  select extensions.unaccent('extensions.unaccent'::regdictionary, texto)
$$;
