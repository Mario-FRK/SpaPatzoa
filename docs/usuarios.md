# Administración de usuarios (solo administrador)

## Qué puede hacer la administradora desde la app
- Ver todas las cuentas (nombre, correo, rol, activa o no).
- **Crear** una cuenta: nombre, correo, rol y contraseña inicial.
- **Cambiar** nombre y rol.
- **Desactivar / reactivar** (nunca se borra: sus reservas y cobros pasados la referencian).
- **Restablecer la contraseña** de alguien (define una nueva).
- Siempre debe quedar **al menos una administradora activa**: la base lo impide (también si alguien intenta
  desactivarse o quitarse el rol a sí misma).
- Cada alta o cambio queda en la **bitácora**.

## Por qué hace falta una función de servidor
Crear una cuenta de acceso o cambiar una contraseña exige la llave `service_role` de Supabase, que da poder
total sobre la base. **Esa llave nunca puede estar en la app** (cualquiera podría sacarla del navegador).
Por eso la app llama a una **Edge Function** (`supabase/functions/admin-usuarios`), que:
1. Verifica con el token de quien llama que sea una administradora **activa** (`perfiles`).
2. Solo entonces usa la llave de servicio —guardada como secreto en Supabase, no en el código— para crear o
   modificar la cuenta.
3. Valida: correo con formato, contraseña de al menos 8 caracteres, rol permitido.

Acciones: `crear`, `restablecer_contrasena`. El cambio de nombre/rol/activo no necesita la función: lo hace la
administradora directo sobre `perfiles` (la política de seguridad solo se lo permite a ella).

## Contraseñas
- La administradora define la contraseña inicial y se la dice a la persona; no pasa por mí ni queda guardada
  en ningún lado de la app.
- Pendiente (futuro): que cada persona pueda cambiar la suya, y el correo de "olvidé mi contraseña".

## Qué falta verificar contra Supabase real
La función de servidor y el inicio de sesión real **no se pueden probar sin tu proyecto**; la pantalla y las reglas
sí están probadas con datos de prueba. Al conectar, probaremos el flujo completo juntos.
