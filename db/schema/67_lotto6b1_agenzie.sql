-- CRIA — 67: agenzie convenzionate (P6) — proposta, approvazione, compenso per contratto concluso, abbonamento.
-- Il commerciale propone, il Responsabile Commerciale (o l'admin) approva. Si può eseguire più volte.

create table if not exists public.agenzie (
    id              uuid primary key default gen_random_uuid(),
    nome            text not null check (length(trim(nome)) > 0),
    email           text,
    telefono        text,
    citta           text,
    persona_id      uuid references public.persone (id) on delete set null,   -- l'account dell'agenzia, quando esiste
    commerciale_id  uuid references public.persone (id) on delete set null,   -- chi la segue
    stato           text not null default 'proposta' check (stato in ('proposta', 'attiva', 'sospesa', 'respinta')),
    proposta_da     uuid references public.persone (id) on delete set null,
    approvata_da    uuid references public.persone (id) on delete set null,
    approvata_il    timestamptz,
    abbonamento_dal date,
    abbonamento_fino date,
    regole          jsonb not null default '{}'::jsonb,   -- compenso per contratto concluso: {"P1":{"tipo":"percentuale","valore":10}}
    note            text,
    creato_il       timestamptz not null default now()
);
alter table public.agenzie enable row level security;

alter table public.vendite add column if not exists agenzia_id uuid references public.agenzie (id) on delete set null;
create index if not exists vendite_agenzia_idx on public.vendite (agenzia_id);

create table if not exists public.compensi_agenzie (
    id          uuid primary key default gen_random_uuid(),
    agenzia_id  uuid not null references public.agenzie (id) on delete restrict,
    vendita_id  uuid references public.vendite (id) on delete set null,
    aliquota    numeric(5, 2),
    importo     numeric(10, 2) not null check (importo >= 0),
    stato       text not null default 'maturato' check (stato in ('maturato', 'pagato')),
    maturata_il date not null default current_date,
    pagata_il   date
);
alter table public.compensi_agenzie enable row level security;

create or replace function public.puo_gestire_agenzie()
returns boolean language sql stable security definer set search_path = ''
as $$ select public.e_admin() or public.ha_funzione('resp_commerciale'); $$;
revoke all on function public.puo_gestire_agenzie() from public, anon;
grant execute on function public.puo_gestire_agenzie() to authenticated;

create or replace function public.agenzia_proponi(il_nome text, la_email text, la_citta text, le_note text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
    io uuid := public.mia_persona();
    nuovo uuid;
begin
    if io is null or not (public.puo_gestire_agenzie()
        or exists (select 1 from public.ruoli where persona_id = io and ruolo = 'commerciale')) then
        raise exception 'Non puoi proporre un’agenzia' using errcode = '42501';
    end if;
    if coalesce(trim(il_nome), '') = '' then raise exception 'Scrivi il nome dell’agenzia' using errcode = '22023'; end if;
    insert into public.agenzie (nome, email, citta, note, proposta_da, commerciale_id)
    values (trim(il_nome), nullif(trim(la_email), ''), nullif(trim(la_citta), ''), nullif(trim(le_note), ''), io,
            case when exists (select 1 from public.ruoli where persona_id = io and ruolo = 'commerciale') then io end)
    returning id into nuovo;
    return nuovo;
end;
$$;

create or replace function public.agenzia_decidi(l_agenzia uuid, la_decisione text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if not public.puo_gestire_agenzie() then
        raise exception 'La convenzione la approva il Responsabile Commerciale' using errcode = '42501';
    end if;
    if la_decisione not in ('attiva', 'sospesa', 'respinta') then raise exception 'Decisione non valida' using errcode = '22023'; end if;
    update public.agenzie set stato = la_decisione,
           approvata_da = public.mia_persona(), approvata_il = now(),
           abbonamento_dal = case when la_decisione = 'attiva' and abbonamento_dal is null then current_date else abbonamento_dal end
     where id = l_agenzia;
end;
$$;

create or replace function public.imposta_agenzia(l_agenzia uuid, le_regole jsonb, il_commerciale text, l_abbonamento_fino date)
returns void language plpgsql security definer set search_path = ''
as $$
declare
    k text; r jsonb;
    chi uuid := case when coalesce(il_commerciale, '') = '' then null else public.persona_da_riferimento(il_commerciale) end;
begin
    if not public.puo_gestire_agenzie() then
        raise exception 'Lo imposta il Responsabile Commerciale' using errcode = '42501';
    end if;
    for k, r in select * from jsonb_each(coalesce(le_regole, '{}'::jsonb)) loop
        if r ->> 'tipo' not in ('percentuale', 'fisso') or coalesce((r ->> 'valore')::numeric, -1) < 0
           or (r ->> 'tipo' = 'percentuale' and (r ->> 'valore')::numeric > 100) then
            raise exception 'Regola non valida per %', k using errcode = '22023';
        end if;
    end loop;
    update public.agenzie set regole = coalesce(le_regole, '{}'::jsonb), commerciale_id = chi, abbonamento_fino = l_abbonamento_fino
     where id = l_agenzia;
end;
$$;

create or replace function public.agenzie_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare io uuid := public.mia_persona(); tutte boolean := public.puo_gestire_agenzie();
begin
    if io is null then return '[]'::jsonb; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object(
        'id', a.id::text, 'nome', a.nome, 'email', coalesce(a.email, ''), 'citta', coalesce(a.citta, ''),
        'stato', a.stato, 'note', coalesce(a.note, ''), 'regole', a.regole,
        'commerciale', coalesce(cp.codice_demo, cp.id::text),
        'commercialeNome', trim(coalesce(cp.nome, '') || ' ' || coalesce(cp.cognome, '')),
        'abbonamentoFino', a.abbonamento_fino,
        'contratti', (select count(*) from public.vendite v where v.agenzia_id = a.id),
        'maturati', (select coalesce(sum(importo), 0) from public.compensi_agenzie c where c.agenzia_id = a.id and c.stato = 'maturato'),
        'pagati', (select coalesce(sum(importo), 0) from public.compensi_agenzie c where c.agenzia_id = a.id and c.stato = 'pagato')
    ) order by a.creato_il desc), '[]'::jsonb)
    from public.agenzie a left join public.persone cp on cp.id = a.commerciale_id
    where tutte or a.proposta_da = io or a.commerciale_id = io);
end;
$$;

create or replace function public.matura_compenso_agenzia()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare regola jsonb; importo numeric;
begin
    if new.agenzia_id is null or new.prodotto is null then return new; end if;
    select regole -> new.prodotto into regola from public.agenzie where id = new.agenzia_id and stato = 'attiva';
    if regola is null then return new; end if;
    importo := case regola ->> 'tipo'
        when 'percentuale' then round(coalesce(new.incassato, 0) * (regola ->> 'valore')::numeric / 100, 2)
        when 'fisso' then (regola ->> 'valore')::numeric else 0 end;
    if importo > 0 then
        insert into public.compensi_agenzie (agenzia_id, vendita_id, aliquota, importo, maturata_il)
        values (new.agenzia_id, new.id, case when regola ->> 'tipo' = 'percentuale' then (regola ->> 'valore')::numeric end, importo, new.data);
    end if;
    return new;
end;
$$;
drop trigger if exists vendite_compenso_agenzia on public.vendite;
create trigger vendite_compenso_agenzia after insert on public.vendite
    for each row execute function public.matura_compenso_agenzia();

revoke all on function public.agenzia_proponi(text, text, text, text) from public, anon;
revoke all on function public.agenzia_decidi(uuid, text) from public, anon;
revoke all on function public.imposta_agenzia(uuid, jsonb, text, date) from public, anon;
revoke all on function public.agenzie_elenco() from public, anon;
revoke all on function public.matura_compenso_agenzia() from public, anon, authenticated;
grant execute on function public.agenzia_proponi(text, text, text, text) to authenticated;
grant execute on function public.agenzia_decidi(uuid, text) to authenticated;
grant execute on function public.imposta_agenzia(uuid, jsonb, text, date) to authenticated;
grant execute on function public.agenzie_elenco() to authenticated;
