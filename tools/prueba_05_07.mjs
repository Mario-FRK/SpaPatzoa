import { crearBase, como, comoAdmin, comoAnon, q } from './pglite_harness.mjs';

let fallos = 0;
const db = await crearBase('../db/');
await db.exec('delete from servicios; delete from cabinas; delete from personal;'); // las pruebas parten sin el catálogo inicial (08)
const ok = async (n, f) => { try { await f(); console.log('  ok  ', n); } catch (e) { fallos++; console.log('  FALLO', n, '->', e.message); } };
const bad = async (n, f, texto) => {
  try { await f(); fallos++; console.log('  FALLO (debió rechazarse)', n); }
  catch (e) {
    if (texto && !e.message.includes(texto)) { fallos++; console.log('  FALLO mensaje distinto', n, '->', e.message); }
    else console.log('  ok   rechazado:', n, '|', e.message.slice(0, 80));
  }
};
const eq = (n, a, b) => { if (JSON.stringify(a) !== JSON.stringify(b)) { fallos++; console.log('  FALLO', n, JSON.stringify(a), '!=', JSON.stringify(b)); } else console.log('  ok  ', n); };

const ADM = '00000000-0000-0000-0000-00000000000a';
const REC = '00000000-0000-0000-0000-00000000000b';
const OFF = '00000000-0000-0000-0000-00000000000c'; // desactivada
const id = (pref, n) => `${pref}0000000-0000-0000-0000-${String(n).padStart(12, '0')}`;
let n = 0;
const uid = () => id('9', ++n);

await db.exec(`
  insert into auth.users values ('${ADM}','a@x.mx'), ('${REC}','b@x.mx'), ('${OFF}','c@x.mx');
  insert into perfiles (id,nombre,rol,activo) values ('${ADM}','Ana','administrador',true), ('${REC}','Beto','recepcionista',true), ('${OFF}','Carla','recepcionista',false);
  insert into servicios (id,nombre,categoria,duracion_min,tipo_precio,precio_centavos) values ('${id('1', 1)}','Relajante','masaje_individual',60,'fijo',100000);
  insert into cabinas (id,nombre) values ('${id('2', 1)}','Cabina 1');
  insert into clientes (id,nombre,telefono) values ('${id('4', 1)}','Lucía','7770000000');
`);

const como_ = async (uidd, f) => { await como(db, uidd); try { return await f(); } finally { await comoAdmin(db); } };
const rpc = (uidd, sql, params) => como_(uidd, () => db.query(sql, params));

console.log('reserva de $1,000 como recepción');
const R = id('6', 1);
await rpc(REC, `select guardar_reserva($1::jsonb)`, [JSON.stringify({ id: R, cliente_id: id('4', 1), partidas: [{ id: id('5', 1), servicio_id: id('1', 1), inicio: '2026-10-12T10:00:00-06:00', cabina_ids: [id('2', 1)] }] })]);
const mov = (uidd, tipo, monto, nota = '', anula = null, idm = uid()) =>
  rpc(uidd, `select registrar_movimiento($1,$2,$3::tipo_movimiento,$4,'efectivo',$5,$6)`, [idm, R, tipo, monto, nota, anula]);

console.log('cobros');
let a1;
await ok('anticipo de $300', async () => { a1 = uid(); await mov(REC, 'anticipo', 30000, '', null, a1); });
await bad('monto cero o negativo', () => mov(REC, 'pago', -100), 'mayor a cero');
await bad('no se cobra de más (faltan $700)', () => mov(REC, 'pago', 80000), 'solo faltan $700');
await ok('pago del resto', () => mov(REC, 'pago', 70000));
await bad('ya está pagada: ni un peso más', () => mov(REC, 'pago', 100), 'Excede el saldo');
await bad('devolución sin motivo', () => mov(REC, 'devolucion', -10000), 'motivo de la devolución');
await bad('devolución con signo positivo', () => mov(REC, 'devolucion', 10000, 'x'), 'monto negativo');
await bad('devolver más de lo recibido', () => mov(REC, 'devolucion', -150000, 'x'), 'más de lo recibido ($1,000)');
await ok('devolución de $100 con motivo', () => mov(REC, 'devolucion', -10000, 'Descuento por demora'));
await bad('anular sin motivo', () => mov(REC, 'anulacion', -30000, '', a1), 'motivo de la anulación');
await bad('anulación por otro monto', () => mov(REC, 'anulacion', -20000, 'x', a1), 'mismo monto');
await bad('anular algo que no existe', () => mov(REC, 'anulacion', -30000, 'x', uid()), 'No se encontró');
await ok('anulación del anticipo (neto: 1000-100-300 = 600)', () => mov(REC, 'anulacion', -30000, 'Se capturó en la reserva equivocada', a1));
await bad('no se anula dos veces', () => mov(REC, 'anulacion', -30000, 'x', a1), 'ya fue anulado');
eq('saldo neto', (await q(db, `select sum(monto_centavos)::int s from movimientos where reserva_id='${R}'`))[0].s, 60000);
eq('registró quién lo capturó', (await q(db, `select distinct registrado_por from movimientos`))[0].registrado_por, REC);
await bad('el libro no se edita', () => db.exec(`update movimientos set monto_centavos=1`), 'solo se agrega');
await bad('ni se borra', () => db.exec(`delete from movimientos`), 'solo se agrega');
await bad('ni se vacía', () => db.exec(`truncate movimientos`), 'solo se agrega');

console.log('bitácora');
eq('registra altas de reserva y cobros', (await q(db, `select count(*)::int c from bitacora where tabla in ('reservas','movimientos')`))[0].c > 0, true);
await rpc(REC, `select cambiar_estado_reserva($1,'confirmada','')`, [R]);
const b = (await q(db, `select campos_modificados, usuario_id from bitacora where tabla='reservas' and accion='cambio' order by id desc limit 1`))[0];
eq('el cambio de estado guarda el campo y quién, sin valores', [b.campos_modificados, b.usuario_id], [['estado'], REC]);
await bad('la bitácora no se edita', () => db.exec(`update bitacora set tabla='x'`), 'solo se agrega');

console.log('seguridad: sin sesión');
await comoAnon(db);
await bad('anon no lee clientes', () => db.query(`select * from clientes`), 'permission denied');
await bad('anon no ejecuta guardar_reserva', () => db.query(`select guardar_reserva('{}')`), 'permission denied');
await comoAdmin(db);

console.log('seguridad: recepción');
await ok('lee reservas, servicios y cobros', () => como_(REC, async () => {
  eq('reservas visibles', (await db.query(`select count(*)::int c from reservas`)).rows[0].c, 1);
  eq('cobros visibles', (await db.query(`select count(*)::int c from movimientos`)).rows[0].c > 0, true);
}));
await ok('crea un cliente', () => como_(REC, () => db.exec(`insert into clientes (id,nombre,telefono) values ('${id('4', 2)}','Marco','7771111111')`)));
await ok('edita un cliente', () => como_(REC, () => db.exec(`update clientes set notas='prefiere aceite de lavanda' where id='${id('4', 2)}'`)));
await bad('NO crea servicios', () => como_(REC, () => db.exec(`insert into servicios (id,nombre,categoria,duracion_min,tipo_precio,precio_centavos) values ('${uid()}','Otro','facial',30,'fijo',1)`)), 'row-level security');
await ok('NO edita servicios (0 filas, sin error)', () => como_(REC, async () => {
  const r = await db.query(`update servicios set nombre='Hackeado' returning id`);
  eq('filas afectadas', r.rows.length, 0);
}));
await ok('NO cambia perfiles (0 filas)', () => como_(REC, async () => {
  const r = await db.query(`update perfiles set rol='administrador' where id='${REC}' returning id`);
  eq('filas afectadas', r.rows.length, 0);
}));
await bad('NO escribe reservas directo', () => como_(REC, () => db.exec(`update reservas set estado='atendida'`)), 'permission denied');
await bad('NO escribe cobros directo', () => como_(REC, () => db.exec(`insert into movimientos (id,reserva_id,tipo,monto_centavos,forma,registrado_por) values ('${uid()}','${R}','pago',1,'efectivo','${REC}')`)), 'permission denied');
await bad('NO borra clientes', () => como_(REC, () => db.exec(`delete from clientes`)), 'permission denied');
await ok('NO lee la bitácora (0 filas)', () => como_(REC, async () => eq('filas', (await db.query(`select * from bitacora`)).rows.length, 0)));

console.log('seguridad: cuenta desactivada');
await ok('no ve nada operativo', () => como_(OFF, async () => {
  eq('clientes', (await db.query(`select * from clientes`)).rows.length, 0);
  eq('reservas', (await db.query(`select * from reservas`)).rows.length, 0);
  eq('su propio perfil sí (para avisarle)', (await db.query(`select * from perfiles`)).rows.length, 1);
}));
await bad('no puede guardar reservas', () => rpc(OFF, `select guardar_reserva($1::jsonb)`, [JSON.stringify({ id: uid(), cliente_id: id('4', 1), partidas: [] })]), 'Sin permiso');
await bad('no puede cobrar', () => mov(OFF, 'pago', 100), 'Sin permiso');

console.log('seguridad: administradora');
await ok('edita catálogo', () => como_(ADM, () => db.exec(`update servicios set notas='Aviso' where id='${id('1', 1)}'`)));
await ok('lee la bitácora', () => como_(ADM, async () => eq('hay filas', (await db.query(`select * from bitacora`)).rows.length > 0, true)));
await ok('desactiva a la recepción', () => como_(ADM, () => db.exec(`update perfiles set activo=false where id='${REC}'`)));
await bad('...y esa persona ya no puede capturar', () => mov(REC, 'pago', 100), 'Sin permiso');
await ok('la reactiva', () => como_(ADM, () => db.exec(`update perfiles set activo=true where id='${REC}'`)));

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
