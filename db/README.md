# Base de datos de Patzoa (Supabase)

Scripts numerados: se corren **en orden**, cada uno una sola vez, en el **SQL Editor** de Supabase
(pega el contenido del archivo y pulsa Run). Si uno falla, no sigas: avísame con el mensaje exacto.

| # | Archivo | Qué hace |
|---|---|---|
| 01 | `01_tipos_y_utilidades.sql` | Extensiones, tipos y funciones comunes |
| 02 | `02_catalogo.sql` | Perfiles (usuarios), servicios, cabinas, personal |
| 03 | `03_clientes.sql` | Clientes (teléfono único, búsqueda sin acentos) |
| 04 | `04_reservas.sql` | Reservas, servicios de cada una, **empalmes** (`guardar_reserva`, `cambiar_estado_reserva`) |
| 05 | `05_movimientos.sql` | Libro de cobros solo-agregar (`registrar_movimiento`) |
| 06 | `06_bitacora.sql` | Bitácora de quién hizo qué |
| 07 | `07_rls.sql` | Seguridad: quién puede ver y escribir qué |
| 08 | `08_datos_iniciales.sql` | Los 40 servicios, 4 cabinas y personal de prueba (**generado** desde la app) |
| 09 | `09_horario_diario.sql` | El spa abre todos los días; el horario queda en `horario_negocio()` (se genera con `tools/generar_09.mjs`) |
| 10 | `10_permisos_funcion.sql` | Permiso para que la función `admin-usuarios` guarde el perfil de cada cuenta nueva |

## Después de los scripts: la primera administradora
1. En Supabase: **Authentication → Users → Add user** → correo y contraseña de la administradora
   (marca "Auto Confirm User"). La contraseña la eliges tú; no se comparte con nadie.
2. En el SQL Editor, con el correo que usaste:

```sql
insert into public.perfiles (id, nombre, correo, rol)
select id, 'Nombre de la administradora', email, 'administrador' from auth.users where email = 'correo@dominio.mx';
```

A partir de ahí, **las demás cuentas se crean desde la pantalla "Usuarios" de la app** (solo la ve la
administradora). Ver `docs/usuarios.md`.

## Datos de demostración (opcional)
- `demo/demo_mes.sql`: reservas, cobros y clientes ficticios del mes en curso, para que Inicio y Reportes
  se vean con vida. Necesita la administradora del paso anterior.
- `demo/limpiar_demo.sql`: lo quita todo (solo lo marcado `DEMO`).

## Reglas que la base hace cumplir
- Una cabina o una masajista no pueden estar en dos reservas a la vez (la cabina incluye 10 min de limpieza;
  la masajista no). Excepción: las sesiones grupales del temazcal (mismo servicio y hora) comparten espacio.
- Cupo del temazcal: 10 personas por sesión.
- Horario: todos los días, 10:00 a 18:00 (se cambia en la función `horario_negocio()`); se permite terminar hasta 20 min después del cierre
  (la **doble confirmación** la pide la app antes de guardar).
- Estados: los finales (atendida, cancelada, no asistió) no se editan; cancelar exige motivo.
- Cobros: no se cobra de más, devolución y anulación con motivo, el libro nunca se edita ni se borra.
- Siempre queda al menos una administradora activa.

## Cómo se probó
`Spa/tools/prueba_*.mjs` corren estos scripts en una base local (PGlite) que imita las políticas de
Supabase. **No** reemplazan probar contra Supabase real: la primera vez que corras los scripts allá, avísame
cualquier error.
