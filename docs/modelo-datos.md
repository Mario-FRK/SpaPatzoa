# Modelo de datos de Patzoa (borrador para revisar antes de escribir SQL)

Sale de lo que ya existe y está probado en la app (repositorios falsos). La idea es que cada repositorio falso
tenga su gemelo de Supabase sin cambiar las pantallas. Un solo negocio y una sola sucursal: **no hay `negocio_id`**
(MedicApp sí lo tiene porque admite varios consultorios; aquí complicaría todo sin beneficio).

## 1. Tablas

| Tabla | Qué guarda | Notas |
|---|---|---|
| `perfiles` | `id` (= usuario de Supabase Auth), `nombre`, `rol` (`administrador` / `recepcion`), `activo` | Se crea al dar de alta al usuario. |
| `servicios` | Catálogo (los 40 actuales): categoría, duración, limpieza, tipo de precio, precio, precio por zona, personas máx., masajistas máx./mín., lugar, grupal, duración por confirmar, notas, activo | Precios en **centavos enteros**. No se borra, se desactiva. |
| `cabinas` | Nombre único, notas, activa | |
| `personal` | Nombre, tipo (masajista / temazcalero…), notas, activo | **No son usuarios de la app**: son datos. |
| `clientes` | Nombre, teléfono, correo, cumpleaños (día/mes), origen, notas, acepta mensajes, activo | Búsqueda sin acentos (como MedicApp). |
| `reservas` | Cliente, estado, notas, motivo de cancelación, `creada_por`, `creada_en` | |
| `partidas` | Un servicio dentro de una reserva: **copia** (snapshot) de nombre, duración, limpieza, precio, lugar, grupal, capacidad, masajistas; más inicio, personas, zonas | Si el catálogo cambia, lo ya reservado no se mueve. |
| `partida_cabinas`, `partida_personal` | Qué cabinas y qué masajistas tiene cada partida | |
| `ocupaciones` | **Una fila por recurso ocupado y rango de tiempo** (cabina o masajista) | Es donde la base impide los empalmes (ver 2). |
| `movimientos` | Libro de cobros: tipo, monto con signo, forma, fecha, quién, nota, a qué anula | **Solo se agrega**: sin UPDATE ni DELETE. |
| `bitacora` | Quién hizo qué y cuándo (altas, cambios de estado, anulaciones) | Solo se agrega. |

## 2. Empalmes: la base los hace cumplir
- Cada partida genera filas en `ocupaciones` con un rango de tiempo. Una **restricción de exclusión** (`btree_gist`)
  rechaza dos filas del mismo recurso con rangos que se traslapan, mientras la reserva esté activa.
- **Cabina:** el rango es `[inicio, fin + limpieza)`. **Masajista:** `[inicio, fin)` (la limpieza no la ocupa).
- Cancelada / no asistió → las filas se marcan inactivas y el hueco queda libre (igual que `estado.ocupa` en la app).
- **Encadenadas:** si el siguiente servicio de la misma visita entra a la misma cabina, el rango de la primera se
  recorta (sin limpieza entre ellos), como ya hace la app.
- **Temazcal (cupo de 10):** una exclusión no sirve (varias reservas comparten sesión). Lo valida la función que
  guarda, contando personas de la misma sesión, con bloqueo para que dos recepciones a la vez no pasen el cupo.
- **Se queda solo en la app** (no en la base): el horario de 10:00–18:00 con tolerancia de 20 min y su doble
  confirmación, y el aviso de "masajista de más/de menos". Son reglas con confirmación humana, no prohibiciones.

## 3. Operaciones atómicas
- `guardar_reserva(jsonb)`: crea o edita la reserva con todas sus partidas, cabinas, masajistas y ocupaciones **en una
  sola operación**, o no hace nada. Revalida los empalmes en la base aunque la pantalla ya los haya revisado.
- `cambiar_estado_reserva(id, estado, motivo)`: respeta el ciclo de vida (los estados finales no se editan; cancelar
  exige motivo) y libera o conserva las ocupaciones.
- `registrar_movimiento(...)`: las mismas reglas que `validarMovimiento` (no cobrar de más, devolución con motivo,
  anular solo anticipos/pagos).

## 4. Seguridad (RLS)
- Todas las tablas con RLS activo; sin sesión no se ve nada.
- **Administrador:** todo. **Recepción:** lee todo lo operativo; crea/edita reservas, clientes y cobros; **no** edita
  catálogo, cabinas ni personal.
- `creada_por` y quién registra un movimiento lo fuerza un trigger (la app no decide a nombre de quién se guarda).
- **Aviso honesto:** "Reportes solo para el administrador" hoy se cumple en el menú y la ruta. Los datos que usa
  (reservas y cobros) recepción sí puede leerlos porque los necesita para trabajar. Si el dueño quiere que recepción
  **no pueda ver el dinero total ni por consulta directa**, hay que separar los cobros con una vista o políticas
  más estrictas. Es una decisión suya (pregunta 3).

## 5. Fotos
Por ahora siguen **dentro de la app** (`assets/`), sin Storage. Pasarlas a un almacenamiento privado tiene sentido
cuando se vendan a otros spas o las suba el dueño desde la app; se deja como paso aparte.

## 6. Orden de los scripts (`Spa/db/`)
`01_tipos_y_utilidades` → `02_catalogo` (perfiles, servicios, cabinas, personal) → `03_clientes` →
`04_reservas` (reservas, partidas, ocupaciones, exclusión, funciones) → `05_movimientos` → `06_bitacora` →
`07_rls` → `08_datos_iniciales` (los 40 servicios, 4 cabinas; **sin** clientes ni reservas de demostración).
Cada uno se prueba con `tools/pglite_harness.mjs` antes de dártelo, y llevará un `README` con el orden.

## 7. Preguntas para Mario
1. **Usuarios reales:** ¿correos del administrador y de recepción? Se crean en el panel de Supabase (Auth) y yo te doy
   el script que les pone nombre y rol. Las contraseñas las eliges tú, no pasan por mí.
2. **Datos de demostración:** ¿la base nueva arranca limpia (solo catálogo, cabinas y las 5 masajistas de prueba) o
   también con las reservas y clientes de ejemplo para enseñarlo? Recomiendo **limpia + un script aparte opcional** de demo.
3. **Dinero visible para recepción:** hoy recepción ve los cobros de cada reserva (los necesita para cobrar el
   anticipo). ¿Está bien que el **reporte** sea solo menú-admin, o el dueño quiere que recepción no pueda ver totales
   ni por consulta directa?
4. De tu proyecto de Supabase necesitaré **solo la URL y la llave pública (`publishable`)**, cuando lleguemos a
   conectar la app. **Nunca** la `service_role` ni la contraseña de la base.
