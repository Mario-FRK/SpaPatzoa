# Conectar Supabase y publicar en web

Todo esto se hace UNA vez. Marca cada paso cuando lo termines; si algo falla, avísame con el mensaje exacto.

## A. Preparar la base (en el panel de Supabase)
1. **SQL Editor** → corre, en orden, los archivos de `Spa/db/`: `01` … `10` (ver `db/README.md`).
   En una base que ya tenía `01`–`08`, corre solo `09` y `10`.
   Uno por uno; si uno da error, no sigas.
2. **Authentication → Users → Add user**: el correo y la contraseña de la administradora
   (marca *Auto Confirm User*). Y desactiva el registro público (*Allow new users to sign up*).
3. **SQL Editor**: el `insert into public.perfiles ...` que viene en `db/README.md` (con ese mismo correo).
4. (Opcional, para la demo) corre `db/demo/demo_mes.sql`.

## B. La función de usuarios
Hace falta para crear cuentas desde la pantalla "Usuarios". Se corre desde la carpeta `Spa`, con la CLI de
Supabase vía `npx` (instalarla con `npm install -g` no está soportado):
```bash
npx supabase login
npx supabase link --project-ref TU_REFERENCIA
npx supabase functions deploy admin-usuarios
```
`TU_REFERENCIA` es la parte de tu URL antes de `.supabase.co`. Es la única pieza que usa la llave secreta,
y la pone Supabase por dentro: **no la copies a ningún lado**.
Sin este paso todo funciona menos "Nuevo usuario" y "Nueva contraseña".

### Si alguien olvida su contraseña
- **Recepción:** la administradora le pone una nueva en "Usuarios".
- **La administradora:** otra administradora se la cambia igual; si no hay otra, desde el SQL Editor:
  `update auth.users set encrypted_password = extensions.crypt('CLAVE_NUEVA', extensions.gen_salt('bf'))
  where email = 'correo@dominio.mx';` (conviene tener **dos** cuentas de administradora).

No hay recuperación por correo: el envío incluido en Supabase es muy limitado y necesitaría un servidor de
correo propio.

## C. Datos de conexión
En Supabase: **Project Settings → API**. Necesitas dos datos y **solo esos dos**:
- **Project URL** (`https://xxxx.supabase.co`)
- **Publishable key** (`sb_publishable_...`) — la pública. **Nunca** la `service_role` / `secret`.

Copia `app/env.example.json` como `app/env.json` y pon tus datos. Ese archivo no se comparte ni se sube.

## D. Probar en tu computadora
```bash
cd Spa/app
flutter run -d chrome --dart-define-from-file=env.json
```
Entra con el correo y contraseña de la administradora. Revisa: Inicio, Agenda, crear una reserva, cobrar,
Reportes, Usuarios.

## E. Publicar en web (para iPhone y cualquier navegador)
```bash
cd Spa/app
flutter build web --release --dart-define-from-file=env.json
```
Sale la carpeta `app/build/web`. Se sube **tal cual** a un hosting de sitios estáticos. Opciones gratuitas y
sencillas (recomiendo la primera):
- **Cloudflare Pages** o **Netlify**: arrastras la carpeta `build/web` y te dan una dirección `https://...`.
- La app usa direcciones con `#` (por ejemplo `.../#/agenda`), así que **no hace falta** configurar redirecciones.

La llave pública va dentro del sitio publicado: es normal y es seguro **porque** la base tiene RLS (ver `db/07_rls.sql`).

### En el iPhone
Abre la dirección en **Safari** → botón Compartir → **Añadir a pantalla de inicio**. Queda como app, con el
logo de Patzoa, sin barra del navegador.

## Qué NO está verificado todavía
- Todo lo que toca Supabase real (inicio de sesión, lecturas, `guardar_reserva`, cobros, la función de
  usuarios): probado solo contra una base local que imita las reglas, **no contra tu proyecto**. La primera
  conexión es la prueba de verdad.
- La vista en un iPhone físico: comprobada con pruebas automáticas del tamaño (393 y 440 px de ancho), no con
  un teléfono.
- Datos compartidos entre dos dispositivos al mismo tiempo: la app vuelve a leer cada
  minuto (y al regresar a ella), así que lo de otra recepcionista tarda hasta un minuto en verse. La base sí evita que
  dos personas reserven la misma cabina.
