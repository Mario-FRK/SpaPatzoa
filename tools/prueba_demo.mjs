import { crearBase, q } from './pglite_harness.mjs';
import fs from 'fs';

const db = await crearBase('../db/');
const A = '00000000-0000-0000-0000-00000000000a';
await db.exec(`insert into auth.users values ('${A}','a@x.mx'); insert into perfiles (id,nombre,rol) values ('${A}','Ana','administrador')`);
const r = async (s) => (await q(db, s))[0];

const t0 = Date.now();
await db.exec(fs.readFileSync('../db/demo/demo_mes.sql', 'utf8'));
console.log('demo cargada en', Date.now() - t0, 'ms');
console.log('reservas', (await r(`select count(*)::int c from reservas`)).c, '| partidas', (await r(`select count(*)::int c from partidas`)).c);
console.log('por estado', JSON.stringify(await q(db, `select estado, count(*)::int c from reservas group by 1 order by 2 desc`)));
console.log('cobros', (await r(`select count(*)::int c from movimientos`)).c, '| total cobrado $', (await r(`select (sum(monto_centavos)/100)::int s from movimientos`)).s);
console.log('días con atendidas', (await r(`select count(distinct (inicio at time zone 'America/Mexico_City')::date)::int c from partidas p join reservas r on r.id=p.reserva_id where r.estado='atendida'`)).c);
console.log('encadenadas', (await r(`select count(*)::int c from (select reserva_id from partidas group by 1 having count(*)>1) x`)).c, '| temazcal', (await r(`select count(*)::int c from partidas where lugar='temazcal'`)).c, '| parejas', (await r(`select count(*)::int c from partidas where personas=2 and lugar='cabina'`)).c);

// Ninguna cabina ni masajista debe quedar empalmada (la restricción lo garantiza; se comprueba igual).
const dup = await r(`select count(*)::int c from ocupaciones a join ocupaciones b on a.id<b.id and a.recurso_id=b.recurso_id and a.durante && b.durante and a.activa and b.activa and not a.grupal and not b.grupal`);
console.log('empalmes:', dup.c);

await db.exec(fs.readFileSync('../db/demo/limpiar_demo.sql', 'utf8'));
console.log('tras limpiar -> reservas', (await r(`select count(*)::int c from reservas`)).c, '| cobros', (await r(`select count(*)::int c from movimientos`)).c, '| clientes', (await r(`select count(*)::int c from clientes`)).c);
const t = await q(db, `select tgname, tgenabled from pg_trigger where tgrelid='public.movimientos'::regclass and tgname like 'movimientos_%' order by 1`);
console.log('triggers del libro:', JSON.stringify(t));
if (t.length !== 2 || t.some((x) => x.tgenabled !== 'O')) { console.log('FALLO: el libro quedó desprotegido'); process.exit(1); } console.log('el libro sigue protegido');
