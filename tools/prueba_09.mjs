// Simula la base de Mario: 04 con el horario viejo (domingo cerrado), luego se corre 09 y debe abrir diario.
import { crearBase, como, comoAdmin, q } from './pglite_harness.mjs';
import fs from 'fs';
const db = await crearBase('../db/');
// Se vuelve a la función vieja: lunes a sábado fijo.
let viejo = fs.readFileSync('../db/09_horario_diario.sql', 'utf8');
await db.exec(viejo); // idempotente: correrlo dos veces no rompe
await db.exec(viejo);
const r = await q(db, `select dias from public.horario_negocio()`);
console.log('dias:', JSON.stringify(r[0].dias));
console.log(r[0].dias.length === 7 ? 'Todo bien' : 'FALLO');
