-- CRIA — 69: l'agenzia interroga il database (P6) — solo il semaforo, con il consenso firmato caricato.
-- Il semaforo lo calcola il database con le stesse regole dell'app (media del giorno di pagamento sugli ultimi 12 mesi:
-- verde ≤ 5, giallo 6-10, rosso oltre 10; un mese insoluto = rosso; meno di 3 mesi rilevati = storico insufficiente).
-- Ogni ricerca resta nel registro. Si può eseguire più volte.

create table if not exists public.agenzia_interrogazioni (
    id              uuid primary key default gen_random_uuid(),
    agenzia_id      uuid not null references public.agenzie (id) on delete cascade,
    da_persona      uuid references public.persone (id) on delete set null,
    codice_fiscale  text not null,
    consenso_file   text not null,
    esito           text not null check (esito in ('verde', 'giallo', 'rosso', 'storico_insufficiente', 'nessun_dato')),
    il              timestamptz not null default now()
);
create index if not exists agenzia_interrogazioni_idx on public.agenzia_interrogazioni (agenzia_id, il desc);
alter table public.agenzia_interrogazioni enable row level security;

-- Il semaforo di un inquilino, solo il colore.
create or replace function public.semaforo_conduttore(la_persona uuid)
returns text language plpgsql stable security definer set search_path = ''
as $$
declare
    r record; n integer := 0; pagati integer := 0; somma numeric := 0; insoluti integer := 0; nonril integer := 0; media numeric;
begin
    for r in
        select m.mese, m.stato::text as stato, m.giorno,
               exists (select 1 from public.segnalazioni s where s.contratto_id = m.contratto_id and s.mese = m.mese and s.contestabile and s.tipo::text <> 'non_rilevato') as ancora_contestabile
          from public.canoni_mese m
         where m.contratto_id in (select p.contratto_id from public.posizioni p where p.persona_id = la_persona and p.verso::text = 'conduttore')
         order by m.mese desc limit 12
    loop
        n := n + 1;
        if r.stato = 'insoluto' then insoluti := insoluti + 1;
        elsif r.stato = 'non_rilevato' then nonril := nonril + 1;
        elsif r.stato in ('verificato', 'confermato') or (r.stato = 'segnalato_pagato' and not r.ancora_contestabile) then
            if r.giorno is not null then pagati := pagati + 1; somma := somma + r.giorno; end if;
        end if;
    end loop;
    if n = 0 then return 'nessun_dato'; end if;
    if insoluti > 0 then return 'rosso'; end if;
    if pagati + nonril < 3 then return 'storico_insufficiente'; end if;
    if pagati = 0 then return 'verde'; end if;
    media := somma / pagati;
    return case when media <= 5 then 'verde' when media <= 10 then 'giallo' else 'rosso' end;
end;
$$;
revoke all on function public.semaforo_conduttore(uuid) from public, anon, authenticated;

create or replace function public.agenzia_interroga(il_cf text, il_consenso text)
returns text language plpgsql security definer set search_path = ''
as $$
declare
    a public.agenzie; io uuid := public.mia_persona(); cf text := upper(regexp_replace(coalesce(il_cf, ''), '\s', '', 'g'));
    p uuid; es text;
begin
    select * into a from public.agenzie where id = public.mia_agenzia_id();
    if a.id is null then raise exception 'Area riservata alle agenzie convenzionate' using errcode = '42501'; end if;
    if a.abbonamento_fino is null or a.abbonamento_fino < current_date then
        raise exception 'Abbonamento non attivo' using errcode = '42501';
    end if;
    if cf !~ '^[A-Z0-9]{16}$' then raise exception 'Codice fiscale non valido' using errcode = '22023'; end if;
    if coalesce(il_consenso, '') = '' or split_part(il_consenso, '/', 1) <> io::text then
        raise exception 'Serve il consenso firmato' using errcode = '22023';
    end if;
    select id into p from public.persone where upper(codice_fiscale) = cf limit 1;
    es := case when p is null then 'nessun_dato' else public.semaforo_conduttore(p) end;
    insert into public.agenzia_interrogazioni (agenzia_id, da_persona, codice_fiscale, consenso_file, esito)
    values (a.id, io, cf, il_consenso, es);
    return es;
end;
$$;

create or replace function public.agenzia_interrogazioni_elenco()
returns jsonb language sql stable security definer set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object('id', i.id::text, 'cf', i.codice_fiscale, 'esito', i.esito, 'il', i.il) order by i.il desc), '[]'::jsonb)
    from public.agenzia_interrogazioni i where i.agenzia_id = public.mia_agenzia_id();
$$;

revoke all on function public.agenzia_interroga(text, text) from public, anon;
revoke all on function public.agenzia_interrogazioni_elenco() from public, anon;
grant execute on function public.agenzia_interroga(text, text) to authenticated;
grant execute on function public.agenzia_interrogazioni_elenco() to authenticated;
