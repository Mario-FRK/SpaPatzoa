// Función de servidor para administrar cuentas. SIN PROBAR contra Supabase real (ver docs/usuarios.md).
//
// Por qué existe: crear cuentas y cambiar contraseñas exige la llave `service_role`, que no puede estar en la
// app. Aquí vive como secreto del proyecto (SUPABASE_SERVICE_ROLE_KEY, que Supabase inyecta solo).
//
// Solo responde a una administradora ACTIVA: se comprueba con el token de quien llama, no con lo que diga el cuerpo.
//
// Acciones (POST, JSON):
//   { "accion": "crear", "correo": "...", "nombre": "...", "rol": "administrador"|"recepcionista", "contrasena": "..." }
//   { "accion": "restablecer_contrasena", "usuario_id": "uuid", "contrasena": "..." }
import { createClient } from 'npm:@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
const responder = (estado: number, cuerpo: Record<string, unknown>) =>
  new Response(JSON.stringify(cuerpo), { status: estado, headers: { ...cors, 'Content-Type': 'application/json' } });

// Supabase está cambiando de llaves: los proyectos nuevos las traen en un JSON; los anteriores, sueltas.
const llave = (variableNueva: string, variableVieja: string): string => {
  try {
    const d = JSON.parse(Deno.env.get(variableNueva) ?? '{}');
    if (typeof d.default === 'string') return d.default;
  } catch { /* formato inesperado: se usa la anterior */ }
  return Deno.env.get(variableVieja)!;
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return responder(405, { error: 'Método no permitido' });

  const url = Deno.env.get('SUPABASE_URL')!;
  const anon = llave('SUPABASE_PUBLISHABLE_KEYS', 'SUPABASE_ANON_KEY');
  const servicio = llave('SUPABASE_SECRET_KEYS', 'SUPABASE_SERVICE_ROLE_KEY');
  const token = req.headers.get('Authorization') ?? '';

  // 1. ¿Quién llama? Se pregunta a Supabase con SU token; luego se revisa que sea administradora activa.
  const comoUsuario = createClient(url, anon, { global: { headers: { Authorization: token } } });
  const { data: sesion } = await comoUsuario.auth.getUser(token.replace(/^Bearer\s+/i, ''));
  if (!sesion?.user) return responder(401, { error: 'Sin sesión' });
  const { data: esAdmin } = await comoUsuario.rpc('es_administrador');
  if (esAdmin !== true) return responder(403, { error: 'Solo la administradora puede hacer esto' });

  let cuerpo: Record<string, string>;
  try { cuerpo = await req.json(); } catch { return responder(400, { error: 'Cuerpo no válido' }); }

  const admin = createClient(url, servicio, { auth: { persistSession: false } });
  const contrasenaValida = (c?: string) => typeof c === 'string' && c.length >= 8;

  if (cuerpo.accion === 'crear') {
    const { correo, nombre, rol, contrasena } = cuerpo;
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(correo ?? '')) return responder(400, { error: 'Correo no válido' });
    if (!nombre?.trim()) return responder(400, { error: 'Escribe el nombre' });
    if (!['administrador', 'recepcionista'].includes(rol)) return responder(400, { error: 'Rol no válido' });
    if (!contrasenaValida(contrasena)) return responder(400, { error: 'La contraseña debe tener al menos 8 caracteres' });

    const { data, error } = await admin.auth.admin.createUser({ email: correo, password: contrasena, email_confirm: true });
    if (error || !data.user) {
      return responder(400, { error: error?.message.includes('already') ? 'Ese correo ya tiene cuenta' : (error?.message ?? 'No se pudo crear') });
    }
    const { error: errPerfil } = await admin.from('perfiles').insert({ id: data.user.id, nombre: nombre.trim(), correo: correo.trim().toLowerCase(), rol });
    if (errPerfil) {
      // No dejar una cuenta sin perfil: se deshace.
      await admin.auth.admin.deleteUser(data.user.id);
      return responder(500, { error: 'No se pudo guardar el perfil' });
    }
    return responder(200, { id: data.user.id });
  }

  if (cuerpo.accion === 'restablecer_contrasena') {
    if (!cuerpo.usuario_id) return responder(400, { error: 'Falta la persona' });
    if (!contrasenaValida(cuerpo.contrasena)) return responder(400, { error: 'La contraseña debe tener al menos 8 caracteres' });
    const { error } = await admin.auth.admin.updateUserById(cuerpo.usuario_id, { password: cuerpo.contrasena });
    if (error) return responder(400, { error: 'No se pudo cambiar la contraseña' });
    return responder(200, { ok: true });
  }

  return responder(400, { error: 'Acción desconocida' });
});
