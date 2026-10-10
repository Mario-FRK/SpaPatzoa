import { crearBase, q } from './pglite_harness.mjs';
const db = await crearBase('../db/');
const r = async (s) => (await q(db, s))[0];
console.log('servicios', (await r('select count(*)::int c from servicios')).c, '| cabinas', (await r('select count(*)::int c from cabinas')).c, '| personal', (await r('select count(*)::int c from personal')).c);
console.log('temazcal', JSON.stringify(await r("select nombre, lugar, grupal, personas_max, tipo_precio from servicios where lugar='temazcal'")));
// Segunda corrida: no debe duplicar.
const sql = (await import('fs')).readFileSync('../db/08_datos_iniciales.sql', 'utf8');
await db.exec(sql);
console.log('tras repetir', (await r('select count(*)::int c from servicios')).c, (await r('select count(*)::int c from cabinas')).c, (await r('select count(*)::int c from personal')).c);
