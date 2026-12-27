-- La función de servidor "admin-usuarios" entra con la llave secreta (rol service_role) y necesita
-- escribir el perfil de cada cuenta nueva. Se da el permiso explícito en vez de confiar en los que
-- Supabase pone por omisión, que han cambiado entre versiones. Es seguro correrlo más de una vez.
grant usage on schema public to service_role;
grant select, insert on public.perfiles to service_role;
