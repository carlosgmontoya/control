-- Torneos, panel de control e historial de los juegos de control.
-- Requiere haber ejecutado antes comun/supabase.sql (tabla scores).
-- Pégalo completo en Supabase → SQL Editor → New query → Run.
-- Se puede volver a ejecutar sin perder datos.
--
-- Administradores iniciales (al final del archivo): carlos.montoya@udb.edu.sv y
-- carlos.montoya@docente.udb.edu.sv. Desde el panel se agregan o quitan otros.

-- ============ Administradores ============
create table if not exists public.admins (
  email text primary key check (email = lower(email))
);
alter table public.admins enable row level security;
-- Nadie lee la tabla directamente; se consulta con es_admin().

create or replace function public.es_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where email = lower(coalesce(auth.jwt() ->> 'email', '')))
$$;

-- Hora del servidor (para que todos los relojes del torneo coincidan).
create or replace function public.hora() returns timestamptz
language sql stable as $$ select now() $$;

-- ============ Ajustes visibles para todos ============
create table if not exists public.ajustes (
  clave text primary key,
  valor jsonb not null
);
alter table public.ajustes enable row level security;
drop policy if exists "leer ajustes" on public.ajustes;
create policy "leer ajustes" on public.ajustes for select to authenticated using (true);
drop policy if exists "admin ajustes" on public.ajustes;
create policy "admin ajustes" on public.ajustes for all to authenticated using (public.es_admin()) with check (public.es_admin());
insert into public.ajustes (clave, valor) values ('historial_publico', 'true') on conflict do nothing;

-- ============ Torneos ============
create table if not exists public.torneos (
  id         bigint generated always as identity primary key,
  nombre     text not null check (char_length(nombre) between 1 and 80),
  etapas     jsonb not null,             -- [{"juego":"nivel","min":5}, ...]
  estado     text not null default 'abierto' check (estado in ('abierto','cerrado')),
  created_at timestamptz not null default now(),
  cerrado_at timestamptz
);
create table if not exists public.sesiones (
  id         bigint generated always as identity primary key,
  torneo_id  bigint not null references public.torneos(id) on delete cascade,
  inicio     timestamptz not null default now(),
  fin        timestamptz not null
);
create table if not exists public.torneo_puntos (
  id         bigint generated always as identity primary key,
  torneo_id  bigint not null references public.torneos(id) on delete cascade,
  sesion_id  bigint not null references public.sesiones(id) on delete cascade,
  etapa      integer not null check (etapa between 0 and 50),
  juego      text not null check (char_length(juego) between 1 and 40),
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nombre     text not null check (char_length(nombre) between 1 and 40),
  puntos     integer not null check (puntos between -100 and 300),
  created_at timestamptz not null default now()
);
create index if not exists torneo_puntos_t_idx on public.torneo_puntos (torneo_id, user_id);

alter table public.torneos enable row level security;
alter table public.sesiones enable row level security;
alter table public.torneo_puntos enable row level security;

drop policy if exists "leer torneos" on public.torneos;
create policy "leer torneos" on public.torneos for select to authenticated using (true);
drop policy if exists "admin torneos" on public.torneos;
create policy "admin torneos" on public.torneos for all to authenticated using (public.es_admin()) with check (public.es_admin());

drop policy if exists "leer sesiones" on public.sesiones;
create policy "leer sesiones" on public.sesiones for select to authenticated using (true);
drop policy if exists "admin sesiones" on public.sesiones;
create policy "admin sesiones" on public.sesiones for all to authenticated using (public.es_admin()) with check (public.es_admin());

-- Cada quien ve sus propios puntos del torneo; el administrador ve todos.
drop policy if exists "leer propios torneo" on public.torneo_puntos;
create policy "leer propios torneo" on public.torneo_puntos for select to authenticated
  using (user_id = auth.uid() or public.es_admin());

-- Solo se guardan puntos propios, durante una sesión activa (30 s de gracia) de un torneo abierto.
-- Se puede jugar en varias sesiones del mismo torneo: para el ranking cuenta la mejor.
create or replace function public.puede_puntuar(t bigint, s bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.sesiones se join public.torneos tt on tt.id = se.torneo_id
                 where se.id = s and se.torneo_id = t and tt.estado = 'abierto'
                   and now() between se.inicio and se.fin + interval '30 seconds')
$$;
drop policy if exists "guardar propios torneo" on public.torneo_puntos;
create policy "guardar propios torneo" on public.torneo_puntos for insert to authenticated
  with check (user_id = auth.uid() and public.puede_puntuar(torneo_id, sesion_id));

-- Abre una sesión ahora mismo con la duración de todas las etapas.
create or replace function public.abrir_sesion(t bigint) returns public.sesiones
language plpgsql security definer set search_path = public as $$
declare r public.sesiones; mins numeric;
begin
  if not public.es_admin() then raise exception 'Solo administradores'; end if;
  select coalesce(sum((e ->> 'min')::numeric), 0) into mins
    from public.torneos tt, jsonb_array_elements(tt.etapas) e where tt.id = t and tt.estado = 'abierto';
  if mins <= 0 then raise exception 'Torneo cerrado o sin etapas'; end if;
  update public.sesiones set fin = now() where torneo_id = t and fin > now();
  insert into public.sesiones (torneo_id, inicio, fin)
    values (t, now() + interval '10 seconds', now() + interval '10 seconds' + mins * interval '1 minute')
    returning * into r;
  return r;
end $$;

-- Puntaje de cada estudiante en cada sesión (nunca baja de 0) y su mejor sesión.
create or replace view public.torneo_sesion_total with (security_invoker = true) as
  select torneo_id, sesion_id, user_id,
         (array_agg(nombre order by created_at desc))[1] as nombre,
         greatest(sum(puntos), 0)::int as total, count(*)::int as retos, max(created_at) as ultimo
  from public.torneo_puntos group by torneo_id, sesion_id, user_id;

-- Ranking del torneo: la MEJOR sesión de cada estudiante.
drop function if exists public.ranking_torneo(bigint);
create or replace function public.ranking_torneo(t bigint)
returns table (user_id uuid, nombre text, total int, sesion_id bigint, retos int, sesiones int)
language sql stable security definer set search_path = public as $$
  select y.user_id, y.nombre, y.total, y.sesion_id, y.retos, y.sesiones from (
    select distinct on (x.user_id) x.user_id, x.nombre, x.total, x.sesion_id, x.retos, x.ultimo,
           (count(*) over (partition by x.user_id))::int as sesiones
    from (select p.sesion_id, p.user_id, (array_agg(p.nombre order by p.created_at desc))[1] as nombre,
                 greatest(sum(p.puntos), 0)::int as total, count(*)::int as retos, max(p.created_at) as ultimo
          from public.torneo_puntos p where p.torneo_id = t group by p.sesion_id, p.user_id) x
    where public.es_admin() or x.user_id = auth.uid()
       or exists (select 1 from public.torneos tt where tt.id = t and tt.estado = 'cerrado')
    order by x.user_id, x.total desc, x.ultimo asc) y
  order by y.total desc, y.ultimo asc
$$;

-- Los 3 primeros (mejor sesión de cada uno): visibles para todos solo cuando el torneo está cerrado.
create or replace function public.podio(t bigint)
returns table (puesto int, nombre text, total int)
language sql stable security definer set search_path = public as $$
  select (row_number() over (order by r.total desc, r.nombre))::int, r.nombre, r.total
  from (select distinct on (x.user_id) x.nombre, x.total
        from (select p.user_id, p.sesion_id, (array_agg(p.nombre order by p.created_at desc))[1] as nombre,
                     greatest(sum(p.puntos), 0)::int as total
              from public.torneo_puntos p where p.torneo_id = t group by p.user_id, p.sesion_id) x
        order by x.user_id, x.total desc) r
  where public.es_admin() or exists (select 1 from public.torneos tt where tt.id = t and tt.estado = 'cerrado')
  order by r.total desc, r.nombre
  limit 3
$$;

-- ============ Etapas en grupo (Carrera, Plano S en línea) ============
-- Quién está conectado a la sesión: cada participante avisa cada 15 s.
create table if not exists public.torneo_presentes (
  sesion_id bigint not null references public.sesiones(id) on delete cascade,
  user_id   uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nombre    text not null,
  visto     timestamptz not null default now(),
  primary key (sesion_id, user_id)
);
create table if not exists public.torneo_grupos (
  sesion_id bigint not null references public.sesiones(id) on delete cascade,
  etapa     integer not null,
  user_id   uuid not null references auth.users(id) on delete cascade,
  grupo     integer not null,
  orden     integer not null,
  primary key (sesion_id, etapa, user_id)
);
alter table public.torneo_presentes enable row level security;
alter table public.torneo_grupos enable row level security;
drop policy if exists "admin presentes" on public.torneo_presentes;
create policy "admin presentes" on public.torneo_presentes for select to authenticated using (public.es_admin());

create or replace function public.presente(s bigint, n text) returns void
language sql security definer set search_path = public as $$
  insert into public.torneo_presentes (sesion_id, user_id, nombre) values (s, auth.uid(), left(n, 40))
  on conflict (sesion_id, user_id) do update set visto = now(), nombre = excluded.nombre
$$;

-- Devuelve el grupo del estudiante en esa etapa. El primero que lo pide arma los grupos
-- con los conectados (grupos de 2 a 4, lo más parejos posible); quien llega tarde juega solo.
create or replace function public.mi_grupo(s bigint, e integer)
returns table (grupo int, orden int, n int, sala text)
language plpgsql security definer set search_path = public as $$
declare tot int; k int;
begin
  perform pg_advisory_xact_lock(s * 100 + e);
  if not exists (select 1 from public.torneo_grupos g where g.sesion_id = s and g.etapa = e) then
    select count(*) into tot from public.torneo_presentes p where p.sesion_id = s and p.visto > now() - interval '45 seconds';
    k := greatest(1, ceil(tot / 4.0)::int);
    insert into public.torneo_grupos (sesion_id, etapa, user_id, grupo, orden)
      select s, e, x.user_id, (x.i % k), (x.i / k)
      from (select p.user_id, (row_number() over (order by random()) - 1)::int as i
            from public.torneo_presentes p where p.sesion_id = s and p.visto > now() - interval '45 seconds') x;
  end if;
  if not exists (select 1 from public.torneo_grupos g where g.sesion_id = s and g.etapa = e and g.user_id = auth.uid()) then
    insert into public.torneo_grupos (sesion_id, etapa, user_id, grupo, orden)
      select s, e, auth.uid(), coalesce(max(g.grupo), 0) + 1000, 0 from public.torneo_grupos g where g.sesion_id = s and g.etapa = e;
  end if;
  return query
    select g.grupo, g.orden,
           (select count(*)::int from public.torneo_grupos h where h.sesion_id = s and h.etapa = e and h.grupo = g.grupo),
           left(md5(s || '-' || e || '-' || g.grupo), 10)
    from public.torneo_grupos g where g.sesion_id = s and g.etapa = e and g.user_id = auth.uid();
end $$;

-- ============ Administradores (los gestiona otro administrador) ============
create or replace function public.listar_admins() returns setof text
language sql stable security definer set search_path = public as $$
  select email from public.admins where public.es_admin() order by email
$$;
create or replace function public.agregar_admin(correo text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.es_admin() then raise exception 'Solo administradores'; end if;
  if position('@' in coalesce(correo, '')) = 0 then raise exception 'Correo no válido'; end if;
  insert into public.admins (email) values (lower(trim(correo))) on conflict do nothing;
end $$;
create or replace function public.quitar_admin(correo text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.es_admin() then raise exception 'Solo administradores'; end if;
  if (select count(*) from public.admins) <= 1 then raise exception 'Debe quedar al menos un administrador'; end if;
  delete from public.admins where email = lower(trim(correo));
end $$;

-- ============ Temporadas (historial del score general) ============
create table if not exists public.temporadas (
  id         bigint generated always as identity primary key,
  nombre     text not null check (char_length(nombre) between 1 and 80),
  publico    boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.temporada_puntajes (
  temporada_id bigint not null references public.temporadas(id) on delete cascade,
  puesto     integer not null,
  user_id    uuid,
  nombre     text not null,
  total      integer not null,
  desafios   integer not null,
  primary key (temporada_id, puesto)
);
-- Copia completa de cada registro borrado al reiniciar (solo administradores).
create table if not exists public.scores_historial (
  temporada_id bigint not null references public.temporadas(id) on delete cascade,
  user_id uuid, juego text, nombre text, puntos int, aciertos int, errores int, segundos int, created_at timestamptz
);
alter table public.temporadas enable row level security;
alter table public.temporada_puntajes enable row level security;
alter table public.scores_historial enable row level security;

drop policy if exists "leer temporadas" on public.temporadas;
create policy "leer temporadas" on public.temporadas for select to authenticated
  using (public.es_admin() or (publico and coalesce((select valor = 'true'::jsonb from public.ajustes where clave = 'historial_publico'), true)));
drop policy if exists "admin temporadas" on public.temporadas;
create policy "admin temporadas" on public.temporadas for update to authenticated using (public.es_admin()) with check (public.es_admin());

drop policy if exists "leer temporada puntajes" on public.temporada_puntajes;
create policy "leer temporada puntajes" on public.temporada_puntajes for select to authenticated
  using (exists (select 1 from public.temporadas t where t.id = temporada_id));   -- hereda la visibilidad de temporadas

drop policy if exists "admin historial" on public.scores_historial;
create policy "admin historial" on public.scores_historial for select to authenticated using (public.es_admin());

-- Guarda el score general como temporada y lo deja en cero.
create or replace function public.cerrar_temporada(n text) returns bigint
language plpgsql security definer set search_path = public as $$
declare tid bigint;
begin
  if not public.es_admin() then raise exception 'Solo administradores'; end if;
  insert into public.temporadas (nombre) values (n) returning id into tid;
  insert into public.temporada_puntajes (temporada_id, puesto, user_id, nombre, total, desafios)
    select tid, row_number() over (order by total desc, nombre), user_id, nombre, total, desafios
    from (select user_id, (array_agg(nombre order by created_at desc))[1] as nombre,
                 greatest(sum(puntos), 0)::int as total, count(*)::int as desafios
          from public.scores group by user_id) x;
  insert into public.scores_historial
    select tid, user_id, juego, nombre, puntos, aciertos, errores, segundos, created_at from public.scores;
  delete from public.scores where true;
  return tid;
end $$;

-- ============ Práctica de los estudiantes (solo administradores) ============
-- con_historial = true incluye lo jugado antes de reiniciar el score general.
drop function if exists public.practica();
create or replace function public.practica(con_historial boolean default false)
returns table (user_id uuid, nombre text, juego text, registros int, aciertos int, errores int, puntos int, ultimo timestamptz)
language sql stable security definer set search_path = public as $$
  select s.user_id, (array_agg(s.nombre order by s.created_at desc))[1], s.juego,
         count(*)::int, sum(s.aciertos)::int, sum(s.errores)::int, sum(s.puntos)::int, max(s.created_at)
  from (select user_id, nombre, juego, aciertos, errores, puntos, created_at from public.scores
        union all
        select user_id, nombre, juego, aciertos, errores, puntos, created_at from public.scores_historial where con_historial) s
  where public.es_admin()
  group by s.user_id, s.juego
  order by 2, 3
$$;

grant execute on function public.es_admin(), public.hora(), public.puede_puntuar(bigint,bigint), public.abrir_sesion(bigint),
  public.ranking_torneo(bigint), public.podio(bigint), public.presente(bigint,text), public.mi_grupo(bigint,integer),
  public.listar_admins(), public.agregar_admin(text), public.quitar_admin(text), public.practica(boolean), public.cerrar_temporada(text) to authenticated;

grant select on public.torneo_sesion_total to authenticated;

-- ============ Administradores iniciales ============
-- Desde el panel de control se pueden agregar y quitar otros.
insert into public.admins (email) values
  ('carlos.montoya@udb.edu.sv'),
  ('carlos.montoya@docente.udb.edu.sv')
on conflict do nothing;
