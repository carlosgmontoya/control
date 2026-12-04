-- Base de datos de los juegos de control (una cuenta por estudiante, puntos de todos los juegos).
-- Pégalo completo en Supabase → SQL Editor → New query → Run.
-- Se puede volver a ejecutar sin perder datos: solo crea lo que falta y actualiza las vistas.

create table if not exists public.scores (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  juego      text not null default 'plans-emparejar' check (char_length(juego) between 1 and 40),
  nombre     text not null check (char_length(nombre) between 1 and 40),
  puntos     integer not null,   -- puntos de UN reto (negativos = errores); límite abajo
  aciertos   integer not null check (aciertos between 0 and 10),
  errores    integer not null check (errores >= 0),
  segundos   integer not null check (segundos >= 0),
  created_at timestamptz not null default now()
);

create index if not exists scores_user_idx on public.scores (user_id);

-- Los errores se guardan como puntos negativos: cada registro entre −1000 y 1000.
alter table public.scores drop constraint if exists scores_puntos_check;
alter table public.scores add constraint scores_puntos_check check (puntos between -1000 and 1000);

alter table public.scores enable row level security;

-- Cualquier estudiante con sesión iniciada puede ver los puntajes.
drop policy if exists "leer puntajes" on public.scores;
create policy "leer puntajes" on public.scores
  for select to authenticated using (true);

-- Cada estudiante solo puede guardar puntajes a su propia cuenta.
drop policy if exists "guardar propios" on public.scores;
create policy "guardar propios" on public.scores
  for insert to authenticated with check (user_id = auth.uid());

-- Tabla general: total acumulado por estudiante en todos los juegos.
create or replace view public.ranking with (security_invoker = true) as
  select user_id,
         (array_agg(nombre order by created_at desc))[1] as nombre,
         greatest(sum(puntos), 0)::int as total,   -- el total nunca baja de 0
         count(*)::int     as desafios
  from public.scores
  group by user_id;

-- Puntos de cada estudiante separados por juego.
create or replace view public.ranking_juego with (security_invoker = true) as
  select user_id, juego,
         sum(puntos)::int as total,
         count(*)::int     as desafios
  from public.scores
  group by user_id, juego;

grant select on public.ranking to authenticated;
grant select on public.ranking_juego to authenticated;
