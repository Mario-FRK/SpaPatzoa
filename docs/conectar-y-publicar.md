# Conectar Supabase y publicar en web

Todo esto se hace UNA vez. Marca cada paso cuando lo termines; si algo falla, avísame con el mensaje exacto.

## A. Preparar la base (en el panel de Supabase)
1. **SQL Editor** → corre, en orden, los archivos de `Spa/db/`: `01` … `08` (ver `db/README.md`).
   Uno por uno; si uno da error, no sigas.
2. **Authentication → Users → Add user**: el correo y la contraseña de la administradora
   (marca *Auto Confirm User*).
3. **SQL Editor**: el `insert into public.perfiles ...` que viene en `db/README.md` (con ese mismo correo).
4. (Opcional, para la demo) corre `db/demo/demo_mes.sql`.

## B. La función de usuarios
Hace falta para crear cuentas desde la pantalla "Usuarios". Necesita la CLI de Supabase:
```bash
npm install -g supabase
supabase login
supabase link --project-ref TU_REFERENCIA
supabase functions deploy admin-usuarios
```
`TU_REFERENCIA` es la parte de tu URL antes de `.supabase.co`. Es la única pieza que usa la llave secreta,
y la pone Supabase por dentro: **no la copies a ningún lado**.
Sin este paso todo funciona menos "Nuevo usuario" y "Nueva contraseña".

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
- Datos compartidos entre dos dispositivos al mismo tiempo: la app lee al abrir y tras cada cambio propio; lo
  que haga otra recepcionista aparece al recargar (no hay actualización en vivo todavía). La base sí evita que
  dos personas reserven la misma cabina.
