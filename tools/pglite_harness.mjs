// Herramienta de pruebas para los scripts SQL: reproduce las políticas de seguridad (RLS) de Supabase en una base
// Postgres que corre en Node (PGlite), sin tocar Supabase.
//
// Se usó en MedicApp para probar cada script ANTES de pedirle a Mario que lo corriera. Lo que simula:
//   * los roles `anon` y `authenticated` (los dos que usa Supabase),
//   * `auth.users` y `auth.uid()` (el usuario "que está conectado" se cambia con `como(db, uid)`),
//   * los esquemas `extensions` y `storage` (con tablas mínimas, para que compilen las políticas de archivos).
// Lo que NO simula: PostgREST (la API), Storage de verdad, correo, ni JWT. Para eso hay que probar contra Supabase.
//
// Uso (desde esta carpeta, una sola vez):  npm install
// Ejemplo de prueba:
//   import { crearBase, como, q } from './pglite_harness.mjs';
//   const db = await crearBase('../db/');                 // carga 01_*.sql, 02_*.sql... en orden
//   await db.exec(`insert into auth.users values ('00000000-0000-0000-0000-000000000001','a@x.mx')`);
//   await como(db, '00000000-0000-0000-0000-000000000001');   // a partir de aquí actúa como ese usuario
//   const filas = await q(db, `select * from mi_tabla`);
//
// Dentro de un archivo de prueba, el patrón que funcionó bien:
//   ok('nombre', sql)      -> la sentencia debe funcionar
//   bad('nombre', sql)     -> la sentencia debe ser RECHAZADA (por política, restricción o trigger)
//   eq('nombre', obtenido, esperado)
// Ojo: una política que niega un UPDATE o DELETE NO da error; afecta 0 filas. Se prueba contando filas, no esperando error.

import { PGlite } from '@electric-sql/pglite';
import { btree_gist } from '@electric-sql/pglite/contrib/btree_gist';
import { unaccent } from '@electric-sql/pglite/contrib/unaccent';
import { pg_trgm } from '@electric-sql/pglite/contrib/pg_trgm';
import fs from 'fs';
import path from 'path';

/** Crea la base, el entorno parecido a Supabase y corre en orden los scripts NN_*.sql de [dir]. */
export async function crearBase(dir) {
  const db = new PGlite({ extensions: { btree_gist, unaccent, pg_trgm } });
  await db.exec(`
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    create schema auth; create schema extensions; create schema storage;
    grant usage on schema public, auth, extensions, storage to anon, authenticated;
    create table auth.users (id uuid primary key, email text);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id), name text, unique (bucket_id, name));
    alter table storage.objects enable row level security;
    grant select, insert, update, delete on storage.objects to authenticated;
  `);
  const archivos = fs.readdirSync(dir).filter((f) => /^\d\d.*\.sql$/.test(f)).sort();
  for (const f of archivos) await db.exec(fs.readFileSync(path.join(dir, f), 'utf8'));
  return db;
}

/** A partir de aquí las sentencias se ejecutan como el usuario [uid] (rol authenticated). */
export const como = (db, uid) =>
  db.exec(`reset role; select set_config('request.jwt.claim.sub','${uid}',false); set role authenticated`);

/** Como un visitante sin sesión (rol anon). */
export const comoAnon = (db) =>
  db.exec(`reset role; select set_config('request.jwt.claim.sub','',false); set role anon`);

/** Como administrador de la base (sin políticas): para preparar datos de prueba. */
export const comoAdmin = (db) => db.exec('reset role');

export const q = async (db, sql) => (await db.query(sql)).rows;
