-- 07_rls.sql
-- Se corre después de 06. Seguridad a nivel de fila (RLS) y permisos.
--
-- Reglas:
--   * Sin sesión (anon) no se ve ni se escribe NADA.
--   * Usuario activo (administrador o recepcionista): lee todo lo operativo.
--   * Recepción: crea y edita clientes; reservas y cobros SOLO por las funciones guardar_reserva,
--     cambiar_estado_reserva y registrar_movimiento (no hay política de escritura directa en esas tablas).
--   * Administrador: además edita catálogo (servicios, cabinas, personal) y perfiles, y lee la bitácora.
--   * Nada se borra desde la app: se desactiva/archiva (las reservas pasadas referencian todo).
--   * Las cuentas de acceso (auth.users) las crea el administrador desde la pantalla de usuarios,
--     mediante una función de servidor con la llave de servicio (ver docs/usuarios.md). La app no la tiene.
--
-- Un UPDATE o DELETE que una política niega NO da error: afecta 0 filas. La app debe exigir fila.

-- Punto de partida cerrado: lo que no se concede aquí, no existe.
revoke all on all tables    in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

alter table public.perfiles         enable row level security;
alter table public.servicios        enable row level security;
alter table public.cabinas          enable row level security;
alter table public.personal         enable row level security;
alter table public.clientes         enable row level security;
alter table public.reservas         enable row level security;
alter table public.partidas         enable row level security;
alter table public.partida_cabinas  enable row level security;
alter table public.partida_personal enable row level security;
alter table public.ocupaciones      enable row level security;
alter table public.movimientos      enable row level security;
alter table public.bitacora         enable row level security;

grant select on public.perfiles, public.servicios, public.cabinas, public.personal, public.clientes,
  public.reservas, public.partidas, public.partida_cabinas, public.partida_personal, public.ocupaciones,
  public.movimientos to authenticated;
grant insert, update on public.servicios, public.cabinas, public.personal to authenticated;
grant insert, update on public.clientes to authenticated;
grant update on public.perfiles to authenticated;
grant select on public.bitacora to authenticated;

-- perfiles: cada quien ve el suyo (aunque esté inactivo, para que la app pueda decirle "tu cuenta está
-- desactivada"); los activos ven a todos (para mostrar quién capturó); solo el administrador modifica.
create policy perfiles_select on public.perfiles for select to authenticated
  using (id = auth.uid() or public.es_usuario_activo());
create policy perfiles_update on public.perfiles for update to authenticated
  using (public.es_administrador()) with check (public.es_administrador());

-- Catálogo: lo ven los activos; lo edita el administrador.
create policy servicios_select on public.servicios for select to authenticated using (public.es_usuario_activo());
create policy servicios_insert on public.servicios for insert to authenticated with check (public.es_administrador());
create policy servicios_update on public.servicios for update to authenticated
  using (public.es_administrador()) with check (public.es_administrador());

create policy cabinas_select on public.cabinas for select to authenticated using (public.es_usuario_activo());
create policy cabinas_insert on public.cabinas for insert to authenticated with check (public.es_administrador());
create policy cabinas_update on public.cabinas for update to authenticated
  using (public.es_administrador()) with check (public.es_administrador());

create policy personal_select on public.personal for select to authenticated using (public.es_usuario_activo());
create policy personal_insert on public.personal for insert to authenticated with check (public.es_administrador());
create policy personal_update on public.personal for update to authenticated
  using (public.es_administrador()) with check (public.es_administrador());

-- Clientes: los activos los ven, crean y editan.
create policy clientes_select on public.clientes for select to authenticated using (public.es_usuario_activo());
create policy clientes_insert on public.clientes for insert to authenticated with check (public.es_usuario_activo());
create policy clientes_update on public.clientes for update to authenticated
  using (public.es_usuario_activo()) with check (public.es_usuario_activo());

-- Reservas, cobros: solo lectura directa; se escribe por las funciones.
create policy reservas_select on public.reservas for select to authenticated using (public.es_usuario_activo());
create policy partidas_select on public.partidas for select to authenticated using (public.es_usuario_activo());
create policy partida_cabinas_select on public.partida_cabinas for select to authenticated using (public.es_usuario_activo());
create policy partida_personal_select on public.partida_personal for select to authenticated using (public.es_usuario_activo());
create policy ocupaciones_select on public.ocupaciones for select to authenticated using (public.es_usuario_activo());
create policy movimientos_select on public.movimientos for select to authenticated using (public.es_usuario_activo());

-- Bitácora: solo el administrador.
create policy bitacora_select on public.bitacora for select to authenticated using (public.es_administrador());

-- Funciones: nada de anon. (Las de reserva y cobro ya tienen su propio revoke/grant.)
revoke execute on function public.es_usuario_activo() from public, anon;
revoke execute on function public.es_administrador() from public, anon;
grant  execute on function public.es_usuario_activo() to authenticated;
grant  execute on function public.es_administrador() to authenticated;
