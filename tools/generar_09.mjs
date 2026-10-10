// Genera db/09_horario_diario.sql a partir de db/04_reservas.sql.
//
// Por qué existe: 04 ya se había corrido en la base de Mario con el horario de lunes a sábado. En vez de
// pedirle que rehaga todo, 09 vuelve a crear SOLO lo que cambió (horario_negocio y guardar_reserva) con
// `create or replace`. Se genera del 04 para que las dos versiones nunca se desfasen.
// Uso (desde tools/):  node generar_09.mjs
import fs from 'fs';

const s = fs.readFileSync('../db/04_reservas.sql', 'utf8');
function trozo(desde, hasta) {
  const a = s.indexOf(desde);
  const b = s.indexOf(hasta, a);
  if (a < 0 || b < 0) throw new Error('No se encontró el trozo: ' + desde);
  return s.slice(a, b).trimEnd();
}

const horario = trozo('-- El horario del negocio, en UN solo lugar.', '-- Estados que ocupan');
const guardar = trozo('create function public.guardar_reserva(p jsonb)', '-- ---- cambiar_estado_reserva');

const salida = `-- 09_horario_diario.sql
-- GENERADO por tools/generar_09.mjs a partir de 04_reservas.sql: no se edita a mano.
--
-- Se corre DESPUÉS del 08 si el 04 ya se había corrido antes de este cambio. Qué hace: el spa abre TODOS los días
-- (antes se rechazaban los domingos) y el horario queda en la función horario_negocio(), un solo lugar fácil de
-- cambiar. Es seguro correrlo más de una vez, y en una base nueva (donde 04 ya trae esto) no cambia nada.

${horario.replace('create function', 'create or replace function')}

${guardar.replace('create function', 'create or replace function')}
`;
fs.writeFileSync('../db/09_horario_diario.sql', salida);
console.log('db/09_horario_diario.sql generado,', salida.length, 'caracteres');
