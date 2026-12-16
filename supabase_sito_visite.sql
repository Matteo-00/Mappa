-- ============================================================
-- Visit Gubbio — contatore visite del sito visitgubbio.eu
-- Si salva solo: pagina, lingua del browser (2 lettere) e data/ora.
-- Nessun dato personale (niente IP, niente cookie, niente identificativi).
-- Il sito registra le visite con la funzione registra_visita();
-- l'area /reports legge i numeri con visite_sito_riepilogo() (solo admin).
-- ============================================================

create table if not exists public.sito_visite (
  id bigint generated always as identity primary key,
  creato_il timestamptz not null default now(),
  pagina text not null check (pagina in ('home', 'sponsor', 'chi-siamo', 'privacy', 'termini')),
  lingua text check (lingua ~ '^[a-z]{2}$')
);

create index if not exists sito_visite_creato_il_idx on public.sito_visite (creato_il);

-- Nessuno legge o scrive la tabella direttamente: si passa dalle funzioni.
alter table public.sito_visite enable row level security;
revoke all on public.sito_visite from anon, authenticated;

-- Registra una pagina vista (chiamata dal sito, anche senza login).
create or replace function public.registra_visita(p_pagina text, p_lingua text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_pagina not in ('home', 'sponsor', 'chi-siamo', 'privacy', 'termini') then
    return;
  end if;
  insert into public.sito_visite (pagina, lingua)
  values (p_pagina, case when lower(p_lingua) ~ '^[a-z]{2}$' then lower(p_lingua) end);
end;
$$;

revoke all on function public.registra_visita(text, text) from public;
grant execute on function public.registra_visita(text, text) to anon, authenticated;

-- Riepilogo per l'area /reports (solo admin). Giorni calcolati sull'ora italiana.
create or replace function public.visite_sito_riepilogo()
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  oggi date := (now() at time zone 'Europe/Rome')::date;
  risultato json;
begin
  if not public.is_admin() then
    raise exception 'Solo gli amministratori possono vedere le visite del sito';
  end if;

  with v as (
    select (creato_il at time zone 'Europe/Rome')::date as giorno, pagina, lingua
    from public.sito_visite
  )
  select json_build_object(
    'totale',   (select count(*) from v),
    'oggi',     (select count(*) from v where giorno = oggi),
    'ultimi7',  (select count(*) from v where giorno > oggi - 7),
    'ultimi30', (select count(*) from v where giorno > oggi - 30),
    'dal',      (select min(giorno) from v),
    'giorni',   (select json_agg(json_build_object('data', g::date, 'n',
                   (select count(*) from v where v.giorno = g::date)) order by g)
                 from generate_series(oggi - 29, oggi, interval '1 day') g),
    'pagine',   (select coalesce(json_agg(json_build_object('nome', pagina, 'n', n) order by n desc), '[]'::json)
                 from (select pagina, count(*) n from v where giorno > oggi - 30 group by pagina) p),
    'lingue',   (select coalesce(json_agg(json_build_object('nome', coalesce(lingua, '?'), 'n', n) order by n desc), '[]'::json)
                 from (select lingua, count(*) n from v where giorno > oggi - 30 group by lingua) l)
  ) into risultato;

  return risultato;
end;
$$;

revoke all on function public.visite_sito_riepilogo() from public;
grant execute on function public.visite_sito_riepilogo() to authenticated;
