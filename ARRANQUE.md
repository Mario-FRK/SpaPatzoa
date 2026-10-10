# ARRANQUE: sistema de reservas para un spa

> **Para quien lea esto (Claude en una conversación nueva):** este archivo contiene todo el contexto para empezar sin
> preguntarle otra vez a Mario lo que ya se decidió. Léelo completo antes de hacer nada, y luego lee los archivos de
> referencia de la sección 6. **No escribas código todavía:** el primer paso es entender el negocio (sección 8).

---

## 1. Quién es Mario y cómo trabaja
- Mario (usuario "MFRK") es desarrollador **en solitario**. **Habla español: responde siempre en español.**
- No domina git todavía (acaba de aprender lo básico); explícale con claridad cuando uses comandos.
- Reglas de trabajo que pidió y que **se mantienen**:
  1. Los comentarios del código explican el **porqué**, no el qué.
  2. **Señalar errores o malas ideas aunque Mario las haya pedido.**
  3. **Un paso a la vez**, validando antes de continuar.
  4. **Nunca adivinar nombres** de tablas, columnas o ids: si falta el dato, preguntar o leerlo del código.
  5. Los scripts SQL van en **archivos separados, numerados**, con su orden de ejecución anotado (un README).
  6. **Verificar que compila** antes de decir que algo está terminado (`flutter analyze`, `flutter test`, `flutter build web`).
  7. Reportar con honestidad: si algo no se probó contra Supabase real, decirlo.
- Prefiere que le **sugieras** cosas y le expliques decisiones, no que decidas en silencio.

## 2. Qué se va a construir
Un sistema de **reservas para un spa** (primero de prueba, para un amigo de Mario; quizá se venda más adelante, "hasta un
punto que se cierre bien"). El nombre y el logo del spa los trae Mario después; mientras tanto se usa un nombre de prueba.
**Es una réplica del enfoque de MedicApp, pero con otro centro de gravedad:** no hay expediente clínico; lo fuerte son
las **reservas de espacios y servicios**.

Lo que Mario ya dijo:
- **Espacios = cabinas** (y probablemente otras áreas). Cada reserva consume espacios.
- **Multiservicio:** cada servicio tiene **duración distinta**.
- **Spa privado:** se puede apartar el spa (completo) por un tiempo, en privado, o para un evento.
- **Evento público** que se va **llenando poco a poco** (lugares que se venden hasta completar un cupo).
- **Recordatorios** a los clientes y manejo de **solicitudes de disponibilidad** (cuando piden lugar y no hay,
  conviene avisar si se libera).
- **Registro contable para el administrador.** El sistema **NO cobra** dentro de la app; solo **registra** los
  movimientos (ingresos, anticipos, propinas, etc.) para que el administrador controle el dinero.
- Mario traerá **el logo y el catálogo de servicios con sus tiempos** en esta conversación nueva.

La diferencia de fondo respecto a MedicApp: en la clínica una cita ocupa **un** recurso (el médico); en el spa una
reserva ocupa **varios a la vez** (cabina + terapeuta, a veces un área compartida con aforo) y puede encadenar varios
servicios seguidos. Ahí está la dificultad del negocio y del modelo de datos.

## 3. Stack y entorno (idéntico a MedicApp)
- **Flutter** (Dart, `sdk: ^3.11.4`), **Supabase** (Postgres + Auth + Storage), **Riverpod 3** (`Notifier`,
  `FutureProvider`, con `retry: (n, e) => null`), **go_router 17** (`ShellRoute`; ojo `go` vs `push`),
  `supabase_flutter ^2.18` (clave pública `publishableKey`), `uuid` (ids v7 generados en el cliente), `pdf` + `printing`
  (PDFs generados en el dispositivo), `crypto`, `file_picker`, `image_picker`.
- Plataformas: **tablet Android, web y Windows**. Español únicamente (`es_MX`). Sin modo offline por ahora.
- **Sistema de Mario:** Windows 11, VS Code. Hay Git Bash y PowerShell. **No es posible compilar Android desde las
  herramientas de Claude** (Gradle falla): Mario corre la app desde su VS Code con `env.json`.
- **Configuración:** `app/env.json` (ignorado por git) con `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY`, que entra con
  `--dart-define-from-file=env.json` (ver `app/env.example.json` y `lib/core/config/env.dart` en MedicApp).
  **La llave `service_role` NUNCA va en la app ni se comparte.**
- Si se agrega un plugin nativo (cámara, selector de archivos), hay que **detener la app y volver a lanzarla**
  (el hot reload da `MissingPluginException`).
- El navegador integrado de Claude sirve para ver la versión web (`flutter build web --dart-define-from-file=env.json`
  y servir `build/web`), pero no hay credenciales de prueba para iniciar sesión.

## 4. Decisión pendiente: ¿la misma base de Supabase o una nueva?
Mario dijo que de momento usaría **el mismo proyecto de Supabase con tablas nuevas**. Mi recomendación (a confirmar con Mario
al empezar):
- **Un proyecto aparte** (el plan gratuito permite dos proyectos, no cuesta nada): el proyecto de MedicApp tiene datos de
  salud con reglas legales distintas; revolverlos complica vender cada producto por separado.
- Lo que se reutiliza es la **forma de hacer las cosas** (aislamiento por negocio, restricciones, pruebas), no la base.
- Si de todos modos comparten proyecto: poner todo en un **esquema propio** (`spa`), y recordar que MedicApp tiene
  funciones y políticas amarradas a médicos (`mi_medico_id`, `crear_organizacion` pide datos de médico, etc.).
Preguntarle y registrar la decisión en `docs/decisiones.md`.

## 5. Lo aprendido en MedicApp que **sí** conviene repetir
**Base de datos**
- **Varios negocios en un solo proyecto:** cada negocio es una fila en `organizaciones`; todas las tablas llevan
  `organizacion_id`; **llaves foráneas compuestas** `(id, organizacion_id)` para que una fila no pueda apuntar a otra de
  un negocio distinto; **RLS activado en todas las tablas** y probado.
- **Funciones auxiliares `SECURITY DEFINER`** para las políticas (`mi_org()`, `soy_propietario()`...), con
  `set search_path = ''`.
- **Restricciones de exclusión** (`btree_gist`) para que no se empalmen dos citas del mismo recurso: la base lo hace
  cumplir, no solo la pantalla. **Ese patrón es la columna vertebral de las reservas.**
- **Función de huecos libres** calculada en la base (`huecos_disponibles` en MedicApp).
- **Bitácora de auditoría solo-agregar**, y **registros que no se editan ni se borran: se corrigen/anulan con motivo**.
  Es el patrón correcto para el **registro contable** (corregir con un movimiento nuevo, no sobrescribir).
- `creado_por` lo fuerza un trigger (el cliente no decide a nombre de quién se registra algo).
- Búsqueda **sin acentos** (`f_unaccent` + índice trigram).
- **Archivos en Storage privado**, con políticas que dependen del acceso a la fila.
- Operaciones atómicas en **funciones SQL** (`SECURITY INVOKER`) cuando dos cambios deben ir juntos o ninguno.
- Un `UPDATE`/`DELETE` que la política niega **no da error: afecta 0 filas**. En la app: `.select('id')` y exigir fila.
- **PostgREST** falla (`PGRST201`) al anidar tablas con **varias llaves hacia la misma tabla**: pedir por separado.

**Pruebas**
- Cada script SQL se prueba **antes de dárselo a Mario**, con el arnés de `tools/pglite_harness.mjs` (lee su cabecera).
- La app se prueba con **repositorios falsos en memoria** (`test/support/fake_*_repo.dart`) y pruebas de widgets.
- En pruebas de widgets, el visor de PDF anima sin parar: no usar `pumpAndSettle` con él en pantalla.
- Un `ListView` dentro de un `AlertDialog` truena (medidas): usar `Column`.

**Aplicación**
- Estructura por funcionalidad: `lib/core/{theme,widgets,router,errors,fechas,supabase,config}` y
  `lib/features/<modulo>/{modelos_*, *_repository, *_page, *_dialogos}`.
- Cada repositorio es una **interfaz** + implementación Supabase + proveedor Riverpod, para poder probar con datos falsos.
- Agenda con vistas de **día (línea de tiempo), semana y mes**, huecos libres, bloqueos, estados de la cita
  (programada, confirmada, en sala, en curso, atendida, cancelada, no asistió), mover y cancelar con motivo.
- Administración de **equipo** (alta por correo: la persona se registra primero, el propietario la agrega), **logo** de
  la clínica en Storage, **tablero de Inicio**, **PDF de recordatorio** de cita (sin datos sensibles).
- Hash/verificación de integridad, etc. (esto último es clínico y **no** aplica al spa).

**Diseño visual** (detalle en `docs/referencia-guia-diseno-medicapp.md`):
un solo color de acento (en el spa saldrá del logo); acento a baja opacidad en rellenos y a color sólido solo en lo
interactivo; **dos radios** (12 para casi todo, 28 para botones tipo pill); **un solo estilo de campo**; colores semánticos
solo en botones de acción; secciones pesadas colapsables; layout por **fracciones** de pantalla y `Wrap` en vez de `Row`
rígido; tipografía de dos niveles. **Ningún widget escribe un color directo: todo sale del tema.**

## 6. Dónde mirar en MedicApp (solo lectura, como referencia)
Carpeta hermana: `C:\Users\ProgSistemas.hm\MFRK\MedicApp\`. Pedirle a Mario que la agregue como **directorio adicional**
de la sesión. **No modificar MedicApp desde aquí.**

| Para qué | Archivo |
|---|---|
| Negocios, miembros, llaves compuestas | `db/02_estructura.sql` |
| Agenda: disponibilidad, empalmes con exclusión, huecos libres, bloqueos | `db/05_agenda.sql` |
| Auditoría solo-agregar | `db/07_auditoria.sql` |
| Funciones auxiliares y políticas RLS, `creado_por` forzado | `db/08_rls.sql` |
| Crear negocio, alta de miembros, perfil | `db/09_funciones_acceso.sql` y `db/17_equipo.sql` |
| Búsqueda sin acentos | `db/10_busqueda_pacientes.sql` |
| Archivos privados (logo, PDFs) | `db/15_storage.sql` |
| Operación atómica como función | `db/13_firmar_consulta.sql` |
| Cómo documentar el orden de scripts | `db/README.md` |
| Tema, widgets y diseño | `app/lib/core/theme/`, `app/lib/core/widgets/` |
| Rutas y menú | `app/lib/core/router/app_router.dart`, `app/lib/core/widgets/app_shell.dart` |
| Agenda (línea de tiempo, semana, mes) | `app/lib/features/agenda/` |
| Equipo, consultorios, logo | `app/lib/features/configuracion/` |
| Tablero de Inicio | `app/lib/features/home/` |
| PDF y recordatorio | `app/lib/features/agenda/recordatorio_pdf.dart` y `app/lib/features/documentos/` |
| Pruebas de la app | `app/test/` y `app/test/support/` |
| Diseño original y decisiones | `docs/01-diseno.md` |

**No copiar** lo propio de salud: ficha clínica, consultas, recetas, estudios, catálogos CIE-10/medicamentos,
firma NOM-004, documentos clínicos.

## 7. Trampas de este entorno (ya nos costaron tiempo)
- **No escribir scripts de edición con `heredoc` de bash cuando llevan barras invertidas** (`\b`, `\n`, `\\`): se
  pierden. **Usa la herramienta de escribir archivos para crear el script `.mjs` y luego ejecútalo con `node`.**
- **Respaldar un archivo grande antes de reescribirlo en bloque** y comprobar que `indexOf >= 0` antes de usar `slice`
  (un `slice(-1)` truncó un archivo). Esto se agrava si no hay git: **iniciar el repositorio desde el primer día**.
- Los nombres de columnas/tablas se verifican en los scripts SQL; no se adivinan.
- Generar texto Dart con `$` y `{}` desde shell es frágil; preferir archivos escritos con la herramienta.

## 8. Cómo empezar (propuesta)
1. **Confirmar** con Mario la sección 4 (¿proyecto de Supabase nuevo o el mismo?) y anotarla.
2. Mario traerá las **respuestas del cuestionario** (`docs/cuestionario-negocio.md`), el **logo** y el **catálogo de
   servicios**. **No inventes reglas del negocio:** pregunta lo que falte. Hay 8 casos difíciles al final del cuestionario
   (sección O): conviértelos en **pruebas** del motor de reservas.
3. **Diseñar el modelo de datos en papel** (`docs/modelo-datos.md`) y revisarlo con Mario antes de escribir SQL.
   Piezas esperadas (a validar con las respuestas): negocio y miembros; espacios (con capacidad y compatibilidad con
   servicios); personal con horarios y habilidades; servicios con variantes, duración, tiempo de limpieza y recursos que
   exigen; reservas con **varias partidas** (servicio + espacio + terapeuta + inicio/fin) y sus estados; bloqueos;
   **spa privado**; **eventos** con cupo e inscripciones; clientes; **lista de espera / solicitudes de disponibilidad**;
   recordatorios; y un **libro de movimientos contables** (solo-agregar, con anulación por contramovimiento).
4. Construir **en este orden**, un paso a la vez y probando cada uno:
   catálogo (servicios, espacios, personal) → **motor de huecos** (el corazón: debe respetar duración, limpieza,
   terapeuta y aforo) → reservas con calendario **por cabina** (una columna por espacio) → clientes → privado y eventos →
   recordatorios y lista de espera → registro contable y reportes para el administrador.
5. **Antes de dar algo por terminado:** `flutter analyze`, `flutter test`, `flutter build web`, y reportar con honestidad
   lo que no se pudo verificar contra Supabase real.

## 9. Preguntas abiertas para Mario (resolver al empezar)
- ¿Proyecto de Supabase nuevo o el mismo? (sección 4)
- Nombre de prueba del spa, y cuándo llega el logo y el catálogo.
- ¿La reserva exige terapeuta asignado, o basta con la cabina? (cuestionario, sección C)
- ¿Los recordatorios serán por WhatsApp/SMS/correo? (afecta si se necesita un servicio externo y su costo)
- ¿Hace falta que el cliente reserve solo desde un enlace público? (cambia seguridad: sin sesión, límites de abuso)
- Alcance del registro contable (solo ingresos o también egresos, comisiones, corte de caja).
