-- demo/limpiar_demo.sql
-- Quita TODO lo que cargó demo_mes.sql (y solo eso: lo marcado como 'DEMO'). No toca clientes, reservas ni
-- cobros reales. Se corre desde el SQL Editor de Supabase (como administrador de la base).
--
-- Por qué desactiva triggers un momento: el libro de cobros está protegido para que NADIE lo borre (ni la
-- app ni el SQL normal); aquí se levanta esa protección SOLO para los cobros de la demo y se vuelve a poner.
-- La bitácora conserva el rastro de las altas (también es solo-agregar y no se toca).

begin;

alter table public.movimientos disable trigger movimientos_inmutable;
alter table public.movimientos disable trigger movimientos_sin_truncate;

delete from public.movimientos
 where reserva_id in (select id from public.reservas where notas = 'DEMO');

alter table public.movimientos enable trigger movimientos_inmutable;
alter table public.movimientos enable trigger movimientos_sin_truncate;

-- Partidas, cabinas, masajistas y ocupaciones se van en cascada con su reserva.
delete from public.reservas where notas = 'DEMO';

-- Clientes de la demo que no se hayan usado en nada real.
delete from public.clientes c
 where c.notas = 'DEMO'
   and not exists (select 1 from public.reservas r where r.cliente_id = c.id);

commit;
