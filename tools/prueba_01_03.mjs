import { crearBase, como, comoAdmin, q } from './pglite_harness.mjs';

let fallos = 0;
const ok = async (n, sql, db) => { try { await db.exec(sql); console.log('  ok  ', n); } catch (e) { fallos++; console.log('  FALLO', n, '->', e.message); } };
const bad = async (n, sql, db) => { try { await db.exec(sql); fallos++; console.log('  FALLO (debió rechazarse)', n); } catch (e) { console.log('  ok   rechazado:', n, '|', e.message.slice(0, 70)); } };
const eq = (n, a, b) => { if (JSON.stringify(a) !== JSON.stringify(b)) { fallos++; console.log('  FALLO', n, JSON.stringify(a), '!=', JSON.stringify(b)); } else console.log('  ok  ', n); };

const db = await crearBase('../db/');
await db.exec('delete from servicios; delete from cabinas; delete from personal;'); // las pruebas parten sin el catálogo inicial (08)
const A = '00000000-0000-0000-0000-00000000000a';
const B = '00000000-0000-0000-0000-00000000000b';
await db.exec(`insert into auth.users values ('${A}','a@x.mx'), ('${B}','b@x.mx')`);

console.log('perfiles');
await ok('alta de administradora', `insert into perfiles (id,nombre,rol) values ('${A}','Ana','administrador')`, db);
await ok('alta de recepción', `insert into perfiles (id,nombre,rol) values ('${B}','Beto','recepcionista')`, db);
await bad('no se puede desactivar a la única administradora', `update perfiles set activo=false where id='${A}'`, db);
await bad('ni cambiarle el rol', `update perfiles set rol='recepcionista' where id='${A}'`, db);
await bad('ni borrarla', `delete from perfiles where id='${A}'`, db);
await ok('sí se puede desactivar a la recepción', `update perfiles set activo=false where id='${B}'`, db);

console.log('servicios');
const s = (id, nombre, extra = '') => `insert into servicios (id,nombre,categoria,duracion_min,tipo_precio,precio_centavos ${extra ? ',' + extra.split('|')[0] : ''}) values ('${id}','${nombre}','masaje_individual',60,'fijo',100000 ${extra ? ',' + extra.split('|')[1] : ''})`;
await ok('servicio válido', s('10000000-0000-0000-0000-000000000001', 'Relajante'), db);
await bad('nombre repetido aunque cambie acento/mayúsculas', s('10000000-0000-0000-0000-000000000002', 'RELÁJANTE'), db);
await bad('precio fijo sin precio', `insert into servicios (id,nombre,categoria,duracion_min,tipo_precio) values ('10000000-0000-0000-0000-000000000003','X','facial',30,'fijo')`, db);
await ok('según valoración sin precio', `insert into servicios (id,nombre,categoria,duracion_min,tipo_precio) values ('10000000-0000-0000-0000-000000000004','Lunares','facial',40,'segun_valoracion')`, db);
await bad('mínimo de masajistas mayor al máximo', s('10000000-0000-0000-0000-000000000005', 'Y', 'terapeutas,terapeutas_min|1,2'), db);

console.log('cabinas y clientes');
await ok('cabina', `insert into cabinas (id,nombre) values ('20000000-0000-0000-0000-000000000001','Cabina 1')`, db);
await bad('cabina repetida', `insert into cabinas (id,nombre) values ('20000000-0000-0000-0000-000000000002','cabina 1')`, db);
await ok('cliente', `insert into clientes (id,nombre,telefono,cumple_dia,cumple_mes) values ('30000000-0000-0000-0000-000000000001','Lucía Hernández','7773413529',29,2)`, db);
await bad('teléfono repetido', `insert into clientes (id,nombre,telefono) values ('30000000-0000-0000-0000-000000000002','Otra','7773413529')`, db);
await bad('teléfono corto', `insert into clientes (id,nombre,telefono) values ('30000000-0000-0000-0000-000000000003','Otra','777')`, db);
await bad('31 de abril no existe', `insert into clientes (id,nombre,telefono,cumple_dia,cumple_mes) values ('30000000-0000-0000-0000-000000000004','Z','7770000001',31,4)`, db);
await bad('día sin mes', `insert into clientes (id,nombre,telefono,cumple_dia) values ('30000000-0000-0000-0000-000000000005','Z','7770000002',5)`, db);
eq('búsqueda sin acentos', (await q(db, `select count(*)::int n from clientes where busqueda like '%lucia hernandez%'`))[0].n, 1);

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
