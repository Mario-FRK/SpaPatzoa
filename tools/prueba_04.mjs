import { crearBase, como, comoAdmin, q } from './pglite_harness.mjs';

let fallos = 0;
const db = await crearBase('../db/');
await db.exec('delete from servicios; delete from cabinas; delete from personal;'); // las pruebas parten sin el catálogo inicial (08)
const ok = async (n, f) => { try { await f(); console.log('  ok  ', n); } catch (e) { fallos++; console.log('  FALLO', n, '->', e.message); } };
// Debe ser rechazado con un mensaje que contenga [texto].
const bad = async (n, f, texto) => {
  try { await f(); fallos++; console.log('  FALLO (debió rechazarse)', n); }
  catch (e) {
    if (texto && !e.message.includes(texto)) { fallos++; console.log('  FALLO mensaje distinto', n, '->', e.message); }
    else console.log('  ok   rechazado:', n, '|', e.message.slice(0, 80));
  }
};
const eq = (n, a, b) => { if (JSON.stringify(a) !== JSON.stringify(b)) { fallos++; console.log('  FALLO', n, JSON.stringify(a), '!=', JSON.stringify(b)); } else console.log('  ok  ', n); };

const U = '00000000-0000-0000-0000-00000000000a';
const id = (pref, n) => `${pref}0000000-0000-0000-0000-${String(n).padStart(12, '0')}`;
const S = { relaj: id('1', 1), facial: id('1', 2), pareja: id('1', 3), danza: id('1', 4), tz: id('1', 5), reduc: id('1', 6) };
const C = [1, 2, 3, 4].map((n) => id('2', n));
const M = [1, 2, 3].map((n) => id('3', n));
const CL = [1, 2, 3, 4].map((n) => id('4', n));
let nres = 0;

await db.exec(`
  insert into auth.users values ('${U}','a@x.mx');
  insert into perfiles (id,nombre,rol) values ('${U}','Ana','administrador');
  insert into servicios (id,nombre,categoria,duracion_min,tipo_precio,precio_centavos,limpieza_min,personas_max,terapeutas,terapeutas_min,lugar,grupal) values
   ('${S.relaj}','Relajante','masaje_individual',60,'fijo',100000,10,1,1,1,'cabina',false),
   ('${S.facial}','Facial','facial',30,'fijo',50000,10,1,1,1,'cabina',false),
   ('${S.pareja}','Pareja','masaje_pareja',60,'fijo',200000,10,2,2,1,'cabina',false),
   ('${S.danza}','Danza 4 Manos','masaje_individual',60,'fijo',180000,10,1,2,2,'cabina',false),
   ('${S.tz}','Temazcal','ritual',120,'por_persona',30000,30,10,1,1,'temazcal',true);
  insert into servicios (id,nombre,categoria,duracion_min,tipo_precio,precio_centavos,precio_zona_centavos,limpieza_min) values
   ('${S.reduc}','Reductivo','masaje_individual',45,'fijo',90000,25000,10);
  insert into cabinas (id,nombre) values ${C.map((c, i) => `('${c}','Cabina ${i + 1}')`).join(',')};
  insert into personal (id,nombre) values ${M.map((m, i) => `('${m}','Masajista ${i + 1}')`).join(',')};
  insert into clientes (id,nombre,telefono) values ${CL.map((c, i) => `('${c}','Cliente ${i + 1}','777000000${i}')`).join(',')};
`);

// Fecha base: lunes 12/oct/2026 (México sin horario de verano: -06:00).
const T = (h, m = 0, dia = 12) => `2026-10-${String(dia).padStart(2, '0')}T${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}:00-06:00`;
const part = (serv, inicio, cab = [], per = [], extra = {}) => ({ id: id('5', ++nres), servicio_id: serv, inicio, cabina_ids: cab, personal_ids: per, ...extra });
const guardar = async (cliente, partidas, rid) => {
  const idr = rid ?? id('6', ++nres);
  await como(db, U);
  try { await db.query(`select guardar_reserva($1::jsonb)`, [JSON.stringify({ id: idr, cliente_id: cliente, notas: '', partidas })]); }
  finally { await comoAdmin(db); }
  return idr;
};
const estado = async (rid, e, motivo = '') => {
  await como(db, U);
  try { await db.query(`select cambiar_estado_reserva($1, $2, $3)`, [rid, e, motivo]); } finally { await comoAdmin(db); }
};

console.log('reserva simple');
let r1;
await ok('crea y copia del catálogo', async () => {
  r1 = await guardar(CL[0], [part(S.relaj, T(10), [C[0]], [M[0]])]);
  const p = (await q(db, `select * from partidas where reserva_id='${r1}'`))[0];
  eq('copia nombre/precio', [p.servicio_nombre, p.precio_centavos, p.duracion_min], ['Relajante', 100000, 60]);
  eq('creada_por la forzó la función', (await q(db, `select creada_por from reservas where id='${r1}'`))[0].creada_por, U);
});
await bad('misma cabina a la misma hora', () => guardar(CL[1], [part(S.relaj, T(10, 30), [C[0]])]), 'Cabina 1 está ocupada');
await bad('la limpieza también ocupa (11:05 cae dentro de 11:00–11:10)', () => guardar(CL[1], [part(S.facial, T(11, 5), [C[0]])]), 'Cabina 1 está ocupada');
await ok('pegada justo al terminar la limpieza (11:10)', () => guardar(CL[1], [part(S.facial, T(11, 10), [C[0]])]));
await ok('otra cabina a la misma hora', () => guardar(CL[2], [part(S.relaj, T(10), [C[1]], [M[1]])]));
await bad('masajista ocupada (aunque la cabina esté libre)', () => guardar(CL[2], [part(S.relaj, T(10, 30), [C[2]], [M[0]])]), 'Masajista 1 ya tiene');
await ok('a la masajista no le cuenta la limpieza: 11:00 en otra cabina', () => guardar(CL[3], [part(S.relaj, T(11), [C[2]], [M[0]])]));
await bad('sin cabina', () => guardar(CL[0], [part(S.relaj, T(15), [])]), 'Falta elegir la cabina');
await bad('masajistas de más', () => guardar(CL[0], [part(S.relaj, T(15), [C[3]], [M[0], M[1]])]), 'lleva 1 masajista');
await ok('pareja con dos masajistas', () => guardar(CL[0], [part(S.pareja, T(15), [C[3]], [M[0], M[1]], { personas: 2 })]));
await bad('personas de más', () => guardar(CL[0], [part(S.relaj, T(13), [C[3]], [], { personas: 2 })]));

console.log('horario');
await bad('antes de abrir', () => guardar(CL[0], [part(S.relaj, T(9), [C[3]])]), 'Antes del horario');
await ok('domingo: abre todos los días', () => guardar(CL[0], [part(S.relaj, T(11, 0, 18), [C[3]])]));
// Un día se puede cerrar editando SOLO horario_negocio() (aquí se simula un festivo los domingos).
const horario = (dias) => db.exec(`create or replace function public.horario_negocio() returns table (abre_min integer, cierra_min integer, tolerancia_min integer, dias integer[]) language sql immutable set search_path = '' as $$ select 600, 1080, 20, array[${dias}] $$`);
await horario('1,2,3,4,5,6');
await bad('con el domingo fuera de horario_negocio() se rechaza',() => guardar(CL[1], [part(S.relaj, T(13, 0, 18), [C[3]])]), 'cerrado');
await horario('1,2,3,4,5,6,7');
await ok('termina a las 18:00 en punto', () => guardar(CL[0], [part(S.relaj, T(17), [C[3]])], undefined));
await ok('termina 15 min tarde: se permite (la doble confirmación es de la app)', () => guardar(CL[1], [part(S.relaj, T(17, 15), [C[2]])]));
await bad('termina 25 min tarde: se rechaza', () => guardar(CL[2], [part(S.relaj, T(17, 25), [C[1]])]), 'se pasa 25 min');

console.log('encadenadas');
let rc;
await ok('masaje y luego facial, misma cabina, sin limpieza entre ellos', async () => {
  rc = await guardar(CL[0], [part(S.relaj, T(12), [C[0]], [M[2]]), part(S.facial, T(13), [C[0]], [M[2]])]);
  const oc = await q(db, `select to_char(lower(durante) at time zone 'America/Mexico_City','HH24:MI') d, to_char(upper(durante) at time zone 'America/Mexico_City','HH24:MI') h from ocupaciones where reserva_id='${rc}' and recurso_tipo='cabina' order by lower(durante)`);
  eq('la primera se recorta a las 13:00; la segunda llega a 13:40', oc.map((x) => [x.d, x.h]), [['12:00', '13:00'], ['13:00', '13:40']]);
});
await bad('otra reserva no entra en la limpieza final (13:30)', () => guardar(CL[1], [part(S.facial, T(13, 30), [C[0]])]), 'Cabina 1 está ocupada');
await ok('sí entra a las 13:40', () => guardar(CL[1], [part(S.facial, T(13, 40), [C[0]])]));
await bad('el cliente no puede estar en dos servicios a la vez', () => guardar(CL[0], [part(S.relaj, T(15), [C[0]]), part(S.facial, T(15, 30), [C[1]])]), 'no puede estar en dos servicios');
await ok('encadenada en cabinas distintas', () => guardar(CL[2], [part(S.relaj, T(14), [C[1]]), part(S.facial, T(15), [C[2]])]));

console.log('temazcal');
await ok('primera reserva: 4 personas, 10:00', async () => { await guardar(CL[0], [part(S.tz, T(10), [], [], { personas: 4 })]); });
await ok('se junta a la misma sesión (misma hora): 5 más', async () => { await guardar(CL[1], [part(S.tz, T(10), [], [], { personas: 5 })]); });
await bad('la sesión se llena (cupo 10)', () => guardar(CL[2], [part(S.tz, T(10), [], [], { personas: 2 })]), 'Solo quedan 1 lugar');
await ok('el último lugar', () => guardar(CL[2], [part(S.tz, T(10), [], [], { personas: 1 })]));
await bad('ahora sí llena', () => guardar(CL[3], [part(S.tz, T(10), [], [], { personas: 1 })]), 'ya está llena');
await bad('otra hora que se traslapa con la sesión (11:00)', () => guardar(CL[3], [part(S.tz, T(11), [], [], { personas: 1 })]), 'temazcal está ocupado');
await bad('temazcal con cabina', () => guardar(CL[3], [part(S.tz, T(15), [C[0]], [], { personas: 1 })]), 'no usa cabinas');
await ok('después de la limpieza (10:00 + 120 + 30 = 12:30)', () => guardar(CL[3], [part(S.tz, T(12, 30), [], [], { personas: 2 })]));
eq('precio por persona', (await q(db, `select precio_centavos from partidas where servicio_id='${S.tz}' and personas=2`))[0].precio_centavos, 60000);
await ok('misma masajista en dos reservas de la misma sesión: no es choque', async () => {
  await guardar(CL[0], [part(S.tz, T(15), [], [M[2]], { personas: 2 })]);
  await guardar(CL[1], [part(S.tz, T(15), [], [M[2]], { personas: 2 })]);
});

console.log('estados');
const rx = await guardar(CL[3], [part(S.relaj, T(16), [C[1]], [M[1]])]);
await bad('cancelar sin motivo', () => estado(rx, 'cancelada', ''), 'motivo');
await ok('cancelar con motivo libera la cabina y la masajista', async () => {
  await estado(rx, 'cancelada', 'Cambió de planes');
  await guardar(CL[0], [part(S.relaj, T(16), [C[1]], [M[1]])]);
});
await bad('una cancelada no se edita', () => guardar(CL[3], [part(S.relaj, T(16), [C[1]])], rx), 'ya está cancelada');
await bad('una cancelada no cambia de estado', () => estado(rx, 'confirmada'), 'ya está cancelada');
await bad('salto inválido: programada → atendida', () => estado(r1, 'atendida'), 'No se puede pasar');
await ok('ciclo normal: confirmada → llegó → en servicio → atendida', async () => {
  for (const e of ['confirmada', 'llego', 'en_servicio', 'atendida']) await estado(r1, e);
});
await bad('la atendida sigue ocupando: nadie entra en su hueco', () => guardar(CL[1], [part(S.relaj, T(10), [C[0]])]), 'Cabina 1 está ocupada');

console.log('edición');
const re = await guardar(CL[3], [part(S.reduc, T(11), [C[3]], [], { zonas: 2 })]);
eq('precio por zonas', (await q(db, `select precio_centavos from partidas where reserva_id='${re}'`))[0].precio_centavos, 50000);
await ok('mover la hora conserva la copia del catálogo', async () => {
  const pid = (await q(db, `select id from partidas where reserva_id='${re}'`))[0].id;
  await db.exec(`update servicios set precio_centavos=1, nombre='Cambiado' where id='${S.reduc}'`);
  await guardar(CL[3], [{ id: pid, servicio_id: S.reduc, inicio: T(12), cabina_ids: [C[3]], personal_ids: [], zonas: 3, personas: 1 }], re);
  const p = (await q(db, `select servicio_nombre, precio_centavos, inicio from partidas where id='${pid}'`))[0];
  eq('nombre original y 3 zonas × 250', [p.servicio_nombre, p.precio_centavos], ['Reductivo', 75000]);
});
await bad('mover a un hueco ocupado', async () => {
  const pid = (await q(db, `select id from partidas where reserva_id='${re}'`))[0].id;
  await guardar(CL[3], [{ id: pid, servicio_id: S.reduc, inicio: T(10, 30), cabina_ids: [C[0]], personal_ids: [] }], re);
}, 'Cabina 1 está ocupada');
eq('un rechazo no deja nada a medias', (await q(db, `select to_char(inicio at time zone 'America/Mexico_City','HH24:MI') h from partidas where reserva_id='${re}'`))[0].h, '12:00');
await bad('servicio desactivado no se puede reservar', async () => {
  await db.exec(`update servicios set activo=false where id='${S.facial}'`);
  await guardar(CL[0], [part(S.facial, T(9, 0, 13), [C[0]])]);
}, 'desactivado');

console.log('respaldo: restricción de exclusión');
await bad('insertar directo dos ocupaciones iguales', async () => {
  const p = (await q(db, `select partida_id, reserva_id, recurso_id, durante from ocupaciones where recurso_tipo='cabina' and activa limit 1`))[0];
  await db.exec(`insert into ocupaciones (partida_id, reserva_id, recurso_tipo, recurso_id, durante, grupal) values ('${p.partida_id}','${p.reserva_id}','cabina','${p.recurso_id}', '${p.durante}', false)`);
}, 'ocupaciones_sin_traslape');

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
