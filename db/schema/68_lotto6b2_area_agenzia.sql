-- CRIA — 68: area dell'agenzia convenzionata (P6) — login, clienti propri, contratti, compensi.
-- L'agenzia si iscrive con la stessa email indicata nella convenzione: a convenzione attiva viene collegata da sola.
-- Il compenso matura solo quando CRIA registra l'incasso (incassato > 0), mai sulla sola segnalazione dell'agenzia.
-- Si può eseguire più volte.

-- ─── Nuovo ruolo «agenzia» ───────────────────────────────────────────────────
do $$
declare nome_vincolo text;
begin
    for nome_vincolo in
        select c.conname from pg_constraint c
         where c.conrelid = 'public.ruoli'::regclass and c.contype = 'c'
           and pg_get_constraintdef(c.oid) ilike '%''avvocato''%'
           and pg_get_constraintdef(c.oid) not ilike '%funzione%'
    loop
        execute format('alter table public.ruoli drop constraint %I', nome_vincolo);
    end loop;
    alter table public.ruoli add constraint ruoli_ruolo_check
        check (ruolo in ('admin', 'interno', 'proprietario', 'inquilino', 'cliente', 'commerciale', 'avvocato', 'agenzia'));
exception when duplicate_object then null;
end $$;

-- ─── Clienti inseriti dall'agenzia ───────────────────────────────────────────
create table if not exists public.agenzie_clienti (
    agenzia_id  uuid not null references public.agenzie (id) on delete cascade,
    persona_id  uuid not null references public.persone (id) on delete cascade,
    creato_il   timestamptz not null default now(),
    primary key (agenzia_id, persona_id)
);
alter table public.agenzie_clienti enable row level security;

-- ─── Collegamento account ↔ agenzia ──────────────────────────────────────────
create or replace function public.agenzia_collega_persona(l_agenzia uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare p uuid;
begin
    select id into p from public.persone
     where lower(email) = (select lower(email) from public.agenzie where id = l_agenzia) and utente_id is not null limit 1;
    if p is null then return; end if;
    update public.agenzie set persona_id = p where id = l_agenzia and persona_id is null;
    insert into public.ruoli (persona_id, ruolo) values (p, 'agenzia') on conflict do nothing;
end;
$$;
revoke all on function public.agenzia_collega_persona(uuid) from public, anon, authenticated;

create or replace function public.agenzia_collega()
returns boolean language plpgsql security definer set search_path = ''
as $$
declare io uuid := public.mia_persona(); a uuid;
begin
    if io is null then return false; end if;
    select id into a from public.agenzie
     where stato = 'attiva' and (persona_id = io or (persona_id is null and lower(email) = (select lower(email) from public.persone where id = io)))
     limit 1;
    if a is null then return false; end if;
    perform public.agenzia_collega_persona(a);
    return true;
end;
$$;

create or replace function public.mia_agenzia_id()
returns uuid language sql stable security definer set search_path = ''
as $$ select id from public.agenzie where persona_id = public.mia_persona() and stato = 'attiva' limit 1; $$;
revoke all on function public.mia_agenzia_id() from public, anon;
grant execute on function public.mia_agenzia_id() to authenticated;

-- All'approvazione si collega l'account, se l'agenzia è già iscritta.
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
    if la_decisione = 'attiva' then perform public.agenzia_collega_persona(l_agenzia); end if;
end;
$$;

-- ─── Lettura per l'agenzia ───────────────────────────────────────────────────
create or replace function public.agenzia_riepilogo()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare a public.agenzie;
begin
    select * into a from public.agenzie where id = public.mia_agenzia_id();
    if a.id is null then return null; end if;
    return jsonb_build_object(
        'nome', a.nome, 'abbonamentoFino', a.abbonamento_fino,
        'clienti', (select count(*) from public.agenzie_clienti where agenzia_id = a.id),
        'contratti', (select count(*) from public.vendite where agenzia_id = a.id),
        'conclusi', (select count(*) from public.vendite where agenzia_id = a.id and incassato > 0),
        'maturati', (select coalesce(sum(importo), 0) from public.compensi_agenzie where agenzia_id = a.id and stato = 'maturato'),
        'pagati', (select coalesce(sum(importo), 0) from public.compensi_agenzie where agenzia_id = a.id and stato = 'pagato'));
end;
$$;

create or replace function public.agenzia_clienti_elenco()
returns jsonb language sql stable security definer set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id::text, 'nome', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')),
        'email', coalesce(p.email, ''), 'telefono', coalesce(p.telefono, ''),
        'contratti', (select count(*) from public.vendite v where v.agenzia_id = c.agenzia_id and v.persona_id = p.id)
    ) order by c.creato_il desc), '[]'::jsonb)
    from public.agenzie_clienti c join public.persone p on p.id = c.persona_id
    where c.agenzia_id = public.mia_agenzia_id();
$$;

create or replace function public.agenzia_contratti_elenco()
returns jsonb language sql stable security definer set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object(
        'id', v.id::text, 'token', v.token, 'data', v.data, 'prodotto', v.prodotto,
        'cliente', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')),
        'valore', v.valore_annuo, 'concluso', v.incassato > 0,
        'compenso', (select coalesce(sum(importo), 0) from public.compensi_agenzie c where c.vendita_id = v.id),
        'compensoStato', (select min(stato) from public.compensi_agenzie c where c.vendita_id = v.id)
    ) order by v.data desc, v.creato_il desc), '[]'::jsonb)
    from public.vendite v left join public.persone p on p.id = v.persona_id
    where v.agenzia_id = public.mia_agenzia_id();
$$;

-- ─── Token e catena di consegna di ogni contratto ───────────────────────────
alter table public.vendite add column if not exists token text unique;

create table if not exists public.catena_contratti (
    id          bigint generated always as identity primary key,
    vendita_id  uuid not null references public.vendite (id) on delete cascade,
    token       text not null,
    evento      text not null check (evento in ('inserito', 'controfirmato', 'preso_in_carico', 'incassato')),
    da_persona  uuid references public.persone (id) on delete set null,
    il          timestamptz not null default now()
);
create index if not exists catena_contratti_vendita_idx on public.catena_contratti (vendita_id, il);
alter table public.catena_contratti enable row level security;

-- ─── Scrittura da parte dell'agenzia: cliente + contratto in un colpo solo ───
create or replace function public.agenzia_registra(il_nome text, il_cognome text, la_email text, il_telefono text,
                                                   il_prodotto text, il_valore numeric, controfirma boolean)
returns text language plpgsql security definer set search_path = ''
as $$
declare
    a uuid := public.mia_agenzia_id(); io uuid := public.mia_persona();
    p uuid; v uuid; tk text;
    mail text := lower(nullif(trim(la_email), ''));
begin
    if a is null then raise exception 'Area riservata alle agenzie convenzionate' using errcode = '42501'; end if;
    if coalesce(trim(il_nome), '') = '' or coalesce(trim(il_cognome), '') = '' then
        raise exception 'Scrivi nome e cognome del cliente' using errcode = '22023';
    end if;
    if not coalesce(controfirma, false) then raise exception 'Serve la controfirma dell’agenzia' using errcode = '22023'; end if;
    if il_prodotto in ('P0', 'P6', 'P7') or not exists (select 1 from public.prodotti where codice = il_prodotto) then
        raise exception 'Prodotto non valido' using errcode = '22023';
    end if;
    if il_valore is not null and il_valore < 0 then raise exception 'Valore non valido' using errcode = '22023'; end if;

    if mail is not null then select id into p from public.persone where lower(email) = mail; end if;
    if p is null then
        insert into public.persone (tipo, nome, cognome, email, telefono)
        values ('fisica', trim(il_nome), trim(il_cognome), mail, nullif(trim(il_telefono), '')) returning id into p;
    end if;
    insert into public.agenzie_clienti (agenzia_id, persona_id) values (a, p) on conflict do nothing;

    tk := 'CRIA-' || upper(substr(md5(random()::text || clock_timestamp()::text || p::text), 1, 10));
    insert into public.vendite (tipo, prodotto, persona_id, valore_annuo, incassato, canale, agenzia_id, stato, token)
    values ('prodotto', il_prodotto, p, il_valore, 0, 'agenzia', a, 'segnalato', tk) returning id into v;
    insert into public.catena_contratti (vendita_id, token, evento, da_persona)
    values (v, tk, 'inserito', io), (v, tk, 'controfirmato', io);
    return tk;
end;
$$;

-- La catena di un contratto, per chi l'ha inserito.
create or replace function public.agenzia_catena(il_token text)
returns jsonb language sql stable security definer set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object('evento', c.evento, 'il', c.il,
        'da', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, ''))) order by c.il, c.id), '[]'::jsonb)
    from public.catena_contratti c
    join public.vendite v on v.id = c.vendita_id and v.agenzia_id = public.mia_agenzia_id()
    left join public.persone p on p.id = c.da_persona
    where c.token = il_token;
$$;

-- Quando CRIA registra il primo incasso la catena si chiude.
create or replace function public.catena_incasso()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
    if new.token is not null and coalesce(new.incassato, 0) > 0 and coalesce(old.incassato, 0) = 0 then
        insert into public.catena_contratti (vendita_id, token, evento) values (new.id, new.token, 'incassato');
    end if;
    return new;
end;
$$;
drop trigger if exists vendite_catena_incasso on public.vendite;
create trigger vendite_catena_incasso after update of incassato on public.vendite
    for each row execute function public.catena_incasso();
revoke all on function public.catena_incasso() from public, anon, authenticated;

-- ─── Il compenso matura quando CRIA registra l'incasso ───────────────────────
create or replace function public.matura_compenso_agenzia()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare regola jsonb; importo numeric;
begin
    if new.agenzia_id is null or new.prodotto is null or coalesce(new.incassato, 0) <= 0 then return new; end if;
    if exists (select 1 from public.compensi_agenzie where vendita_id = new.id) then return new; end if;
    select regole -> new.prodotto into regola from public.agenzie where id = new.agenzia_id and stato = 'attiva';
    if regola is null then return new; end if;
    importo := case regola ->> 'tipo'
        when 'percentuale' then round(new.incassato * (regola ->> 'valore')::numeric / 100, 2)
        when 'fisso' then (regola ->> 'valore')::numeric else 0 end;
    if importo > 0 then
        insert into public.compensi_agenzie (agenzia_id, vendita_id, aliquota, importo, maturata_il)
        values (new.agenzia_id, new.id, case when regola ->> 'tipo' = 'percentuale' then (regola ->> 'valore')::numeric end, importo, current_date);
    end if;
    return new;
end;
$$;
drop trigger if exists vendite_compenso_agenzia on public.vendite;
create trigger vendite_compenso_agenzia after insert or update of incassato on public.vendite
    for each row execute function public.matura_compenso_agenzia();

revoke all on function public.agenzia_collega() from public, anon;
revoke all on function public.agenzia_riepilogo() from public, anon;
revoke all on function public.agenzia_clienti_elenco() from public, anon;
revoke all on function public.agenzia_contratti_elenco() from public, anon;
revoke all on function public.agenzia_registra(text, text, text, text, text, numeric, boolean) from public, anon;
revoke all on function public.agenzia_catena(text) from public, anon;
revoke all on function public.agenzia_decidi(uuid, text) from public, anon;
grant execute on function public.agenzia_collega() to authenticated;
grant execute on function public.agenzia_riepilogo() to authenticated;
grant execute on function public.agenzia_clienti_elenco() to authenticated;
grant execute on function public.agenzia_contratti_elenco() to authenticated;
grant execute on function public.agenzia_registra(text, text, text, text, text, numeric, boolean) to authenticated;
grant execute on function public.agenzia_catena(text) to authenticated;
grant execute on function public.agenzia_decidi(uuid, text) to authenticated;
