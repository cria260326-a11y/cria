-- CRIA — 79 · Lotto 10: personale e paghe.
-- Dipendenti, turni, assenze (ferie/permessi/malattia con approvazione), stipendi mensili, pagamenti in uscita.
-- Vede e gestisce: admin e Responsabile amministrativo. La Tesoreria vede stipendi e pagamenti ed esegue i pagamenti.
-- Nessun altro vede importi di stipendi. Solo registrazioni nel CRM: nessun bonifico reale parte da qui.
-- Si può rieseguire.

create table if not exists public.dipendenti (
    id uuid primary key default gen_random_uuid(),
    nome text not null,
    cognome text not null,
    ruolo_aziendale text,
    tipo_contratto text not null default 'indeterminato' check (tipo_contratto in ('indeterminato', 'determinato', 'apprendistato', 'collaborazione', 'stage')),
    assunto_il date,
    cessato_il date,
    lordo_mensile numeric(12, 2) not null default 0 check (lordo_mensile >= 0),
    trattenute_perc numeric(5, 2) not null default 0 check (trattenute_perc >= 0 and trattenute_perc < 100),
    note text,
    creato_il timestamptz not null default now()
);

create table if not exists public.turni (
    id uuid primary key default gen_random_uuid(),
    dipendente_id uuid not null references public.dipendenti (id) on delete cascade,
    giorno date not null,
    inizio time not null,
    fine time not null check (fine > inizio),
    nota text,
    unique (dipendente_id, giorno, inizio)
);

create table if not exists public.assenze (
    id uuid primary key default gen_random_uuid(),
    dipendente_id uuid not null references public.dipendenti (id) on delete cascade,
    tipo text not null check (tipo in ('ferie', 'permesso', 'malattia')),
    dal date not null,
    al date not null check (al >= dal),
    nota text,
    stato text not null default 'richiesta' check (stato in ('richiesta', 'approvata', 'rifiutata')),
    registrata_da uuid,
    decisa_da uuid,
    decisa_il timestamptz,
    creata_il timestamptz not null default now()
);

create table if not exists public.stipendi (
    id uuid primary key default gen_random_uuid(),
    dipendente_id uuid not null references public.dipendenti (id) on delete cascade,
    mese date not null check (extract(day from mese) = 1),
    lordo numeric(12, 2) not null,
    trattenute numeric(12, 2) not null default 0,
    netto numeric(12, 2) generated always as (lordo - trattenute) stored,
    stato text not null default 'da_approvare' check (stato in ('da_approvare', 'approvato', 'pagato')),
    approvato_da uuid,
    approvato_il timestamptz,
    pagato_il timestamptz,
    unique (dipendente_id, mese)
);

create table if not exists public.pagamenti_uscita (
    id uuid primary key default gen_random_uuid(),
    tipo text not null check (tipo in ('stipendio', 'fornitore', 'provvigione', 'compenso_avvocato', 'altro')),
    descrizione text not null,
    beneficiario text not null,
    importo numeric(12, 2) not null check (importo > 0),
    scadenza date,
    stato text not null default 'da_approvare' check (stato in ('da_approvare', 'approvato', 'pagato', 'rifiutato')),
    origine_id uuid,
    creato_da uuid,
    creato_il timestamptz not null default now(),
    approvato_da uuid,
    approvato_il timestamptz,
    motivo_rifiuto text,
    pagato_da uuid,
    pagato_il timestamptz
);

alter table public.dipendenti enable row level security;
alter table public.turni enable row level security;
alter table public.assenze enable row level security;
alter table public.stipendi enable row level security;
alter table public.pagamenti_uscita enable row level security;

create or replace function public.e_paghe()
returns boolean language sql stable security definer set search_path = ''
as $$ select public.e_admin() or public.ha_funzione('resp_amministrativo'); $$;

create or replace function public.e_paghe_vista()
returns boolean language sql stable security definer set search_path = ''
as $$ select public.e_paghe() or public.ha_funzione('tesoreria'); $$;

-- ---------------------------------------------------------------- dipendenti
create or replace function public.dipendenti_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not public.e_paghe_vista() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', d.id::text, 'nome', d.nome, 'cognome', d.cognome, 'ruolo', d.ruolo_aziendale,
        'contratto', d.tipo_contratto, 'assuntoIl', d.assunto_il, 'cessatoIl', d.cessato_il, 'lordo', d.lordo_mensile,
        'trattenutePerc', d.trattenute_perc, 'note', d.note) order by (d.cessato_il is not null), d.cognome, d.nome), '[]'::jsonb)
        from public.dipendenti d);
end;
$$;

create or replace function public.dipendente_salva(l_id uuid, il_nome text, il_cognome text, il_ruolo text, il_contratto text,
    l_assunto date, il_lordo numeric, le_trattenute numeric, le_note text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare r uuid;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if coalesce(btrim(il_nome), '') = '' or coalesce(btrim(il_cognome), '') = '' then raise exception 'Mancano nome e cognome' using errcode = '22023'; end if;
    if il_contratto not in ('indeterminato', 'determinato', 'apprendistato', 'collaborazione', 'stage') then raise exception 'Scegli il contratto' using errcode = '22023'; end if;
    if coalesce(il_lordo, -1) < 0 or coalesce(le_trattenute, -1) < 0 or le_trattenute >= 100 then raise exception 'Importi non validi' using errcode = '22023'; end if;
    if l_id is null then
        insert into public.dipendenti (nome, cognome, ruolo_aziendale, tipo_contratto, assunto_il, lordo_mensile, trattenute_perc, note)
        values (btrim(il_nome), btrim(il_cognome), nullif(btrim(il_ruolo), ''), il_contratto, l_assunto, il_lordo, le_trattenute, nullif(btrim(le_note), ''))
        returning id into r;
    else
        update public.dipendenti set nome = btrim(il_nome), cognome = btrim(il_cognome), ruolo_aziendale = nullif(btrim(il_ruolo), ''),
            tipo_contratto = il_contratto, assunto_il = l_assunto, lordo_mensile = il_lordo, trattenute_perc = le_trattenute, note = nullif(btrim(le_note), '')
        where id = l_id returning id into r;
        if r is null then raise exception 'Dipendente non trovato' using errcode = 'P0002'; end if;
    end if;
    return r;
end;
$$;

create or replace function public.dipendente_cessa(l_id uuid, la_data date)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    update public.dipendenti set cessato_il = la_data where id = l_id;
end;
$$;

-- ---------------------------------------------------------------- turni e assenze
create or replace function public.turni_elenco(dal date, al date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', t.id::text, 'dipendenteId', t.dipendente_id::text, 'giorno', t.giorno,
        'inizio', to_char(t.inizio, 'HH24:MI'), 'fine', to_char(t.fine, 'HH24:MI'), 'nota', t.nota) order by t.giorno, t.inizio), '[]'::jsonb)
        from public.turni t where t.giorno between dal and al);
end;
$$;

create or replace function public.turno_aggiungi(il_dipendente uuid, il_giorno date, l_inizio time, la_fine time, la_nota text default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare r uuid;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if il_giorno is null or l_inizio is null or la_fine is null or la_fine <= l_inizio then raise exception 'Orario non valido' using errcode = '22023'; end if;
    if exists (select 1 from public.assenze a where a.dipendente_id = il_dipendente and a.stato = 'approvata' and il_giorno between a.dal and a.al) then
        raise exception 'Il dipendente è assente quel giorno' using errcode = '22023';
    end if;
    insert into public.turni (dipendente_id, giorno, inizio, fine, nota) values (il_dipendente, il_giorno, l_inizio, la_fine, nullif(btrim(la_nota), ''))
    returning id into r;
    return r;
end;
$$;

create or replace function public.turno_elimina(l_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    delete from public.turni where id = l_id;
end;
$$;

create or replace function public.assenze_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', a.id::text, 'dipendenteId', a.dipendente_id::text, 'tipo', a.tipo, 'dal', a.dal, 'al', a.al,
        'nota', a.nota, 'stato', a.stato) order by (a.stato = 'richiesta') desc, a.dal desc), '[]'::jsonb)
        from public.assenze a);
end;
$$;

create or replace function public.assenza_registra(il_dipendente uuid, il_tipo text, il_dal date, l_al date, la_nota text default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare r uuid;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if il_tipo not in ('ferie', 'permesso', 'malattia') or il_dal is null or l_al is null or l_al < il_dal then raise exception 'Date non valide' using errcode = '22023'; end if;
    insert into public.assenze (dipendente_id, tipo, dal, al, nota, registrata_da) values (il_dipendente, il_tipo, il_dal, l_al, nullif(btrim(la_nota), ''), public.mia_persona())
    returning id into r;
    return r;
end;
$$;

create or replace function public.assenza_decidi(l_id uuid, l_esito text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if l_esito not in ('approvata', 'rifiutata') then raise exception 'Scegli l''esito' using errcode = '22023'; end if;
    update public.assenze set stato = l_esito, decisa_da = public.mia_persona(), decisa_il = now() where id = l_id and stato = 'richiesta';
    if not found then raise exception 'Richiesta non trovata o già decisa' using errcode = 'P0002'; end if;
end;
$$;

-- Ore del mese per dipendente: somma dei turni, meno quelli in giorni di assenza approvata.
create or replace function public.ore_mese(il_mese date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare inizio date := date_trunc('month', il_mese)::date;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('dipendenteId', x.dipendente_id::text, 'ore', round(x.ore::numeric, 2))), '[]'::jsonb)
        from (select t.dipendente_id, sum(extract(epoch from (t.fine - t.inizio)) / 3600.0) as ore
              from public.turni t
              where t.giorno >= inizio and t.giorno < (inizio + interval '1 month')::date
                and not exists (select 1 from public.assenze a where a.dipendente_id = t.dipendente_id and a.stato = 'approvata' and t.giorno between a.dal and a.al)
              group by t.dipendente_id) x);
end;
$$;

-- ---------------------------------------------------------------- stipendi
create or replace function public.stipendi_elenco(il_mese date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not public.e_paghe_vista() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id::text, 'dipendenteId', s.dipendente_id::text,
        'dipendente', d.cognome || ' ' || d.nome, 'lordo', s.lordo, 'trattenute', s.trattenute, 'netto', s.netto, 'stato', s.stato,
        'approvatoIl', s.approvato_il, 'pagatoIl', s.pagato_il) order by d.cognome, d.nome), '[]'::jsonb)
        from public.stipendi s join public.dipendenti d on d.id = s.dipendente_id
        where s.mese = date_trunc('month', il_mese)::date);
end;
$$;

-- Crea i cedolini del mese per chi è in forza e non ce l'ha ancora.
create or replace function public.stipendi_genera(il_mese date)
returns integer language plpgsql security definer set search_path = ''
as $$
declare m date := date_trunc('month', il_mese)::date; n integer;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    insert into public.stipendi (dipendente_id, mese, lordo, trattenute)
    select d.id, m, d.lordo_mensile, round(d.lordo_mensile * d.trattenute_perc / 100, 2)
    from public.dipendenti d
    where (d.assunto_il is null or d.assunto_il < (m + interval '1 month')::date) and (d.cessato_il is null or d.cessato_il >= m)
    on conflict (dipendente_id, mese) do nothing;
    get diagnostics n = row_count;
    return n;
end;
$$;

create or replace function public.stipendio_modifica(l_id uuid, il_lordo numeric, le_trattenute numeric)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if coalesce(il_lordo, -1) < 0 or coalesce(le_trattenute, -1) < 0 or le_trattenute > il_lordo then raise exception 'Importi non validi' using errcode = '22023'; end if;
    update public.stipendi set lordo = il_lordo, trattenute = le_trattenute where id = l_id and stato = 'da_approvare';
    if not found then raise exception 'Stipendio non trovato o già approvato' using errcode = 'P0002'; end if;
end;
$$;

-- Approvare uno stipendio lo mette in coda ai pagamenti in uscita.
create or replace function public.stipendio_approva(l_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare s public.stipendi; d public.dipendenti;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    select * into s from public.stipendi where id = l_id for update;
    if not found or s.stato <> 'da_approvare' then raise exception 'Stipendio non trovato o già approvato' using errcode = 'P0002'; end if;
    select * into d from public.dipendenti where id = s.dipendente_id;
    update public.stipendi set stato = 'approvato', approvato_da = public.mia_persona(), approvato_il = now() where id = l_id;
    insert into public.pagamenti_uscita (tipo, descrizione, beneficiario, importo, scadenza, stato, origine_id, creato_da, approvato_da, approvato_il)
    values ('stipendio', 'Stipendio ' || to_char(s.mese, 'MM/YYYY'), d.cognome || ' ' || d.nome, s.netto, (s.mese + interval '1 month')::date - 1,
            'approvato', s.id, public.mia_persona(), public.mia_persona(), now());
    perform public.registra_accesso('stipendio', l_id);
end;
$$;

-- ---------------------------------------------------------------- pagamenti in uscita
create or replace function public.pagamenti_uscita_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not public.e_paghe_vista() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id::text, 'tipo', p.tipo, 'descrizione', p.descrizione, 'beneficiario', p.beneficiario,
        'importo', p.importo, 'scadenza', p.scadenza, 'stato', p.stato, 'creatoIl', p.creato_il, 'approvatoIl', p.approvato_il,
        'motivoRifiuto', p.motivo_rifiuto, 'pagatoIl', p.pagato_il,
        'creatoDa', (select trim(coalesce(x.nome, '') || ' ' || coalesce(x.cognome, '')) from public.persone x where x.id = p.creato_da),
        'approvatoDa', (select trim(coalesce(x.nome, '') || ' ' || coalesce(x.cognome, '')) from public.persone x where x.id = p.approvato_da),
        'pagatoDa', (select trim(coalesce(x.nome, '') || ' ' || coalesce(x.cognome, '')) from public.persone x where x.id = p.pagato_da)
    ) order by (p.stato = 'da_approvare') desc, (p.stato = 'approvato') desc, p.scadenza nulls last, p.creato_il desc), '[]'::jsonb)
    from public.pagamenti_uscita p);
end;
$$;

create or replace function public.pagamento_uscita_crea(il_tipo text, la_descrizione text, il_beneficiario text, l_importo numeric, la_scadenza date default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare r uuid;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if il_tipo not in ('fornitore', 'provvigione', 'compenso_avvocato', 'altro') then raise exception 'Scegli il tipo' using errcode = '22023'; end if;
    if coalesce(btrim(la_descrizione), '') = '' or coalesce(btrim(il_beneficiario), '') = '' or coalesce(l_importo, 0) <= 0 then raise exception 'Mancano descrizione, beneficiario o importo' using errcode = '22023'; end if;
    insert into public.pagamenti_uscita (tipo, descrizione, beneficiario, importo, scadenza, creato_da)
    values (il_tipo, btrim(la_descrizione), btrim(il_beneficiario), l_importo, la_scadenza, public.mia_persona()) returning id into r;
    return r;
end;
$$;

-- Chi approva non è chi ha creato il pagamento (salvo l'admin).
create or replace function public.pagamento_uscita_approva(l_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare p public.pagamenti_uscita;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    select * into p from public.pagamenti_uscita where id = l_id for update;
    if not found or p.stato <> 'da_approvare' then raise exception 'Pagamento non trovato o già deciso' using errcode = 'P0002'; end if;
    if p.creato_da is not null and p.creato_da = public.mia_persona() and not public.e_admin() then
        raise exception 'Lo deve approvare un''altra persona' using errcode = '42501';
    end if;
    update public.pagamenti_uscita set stato = 'approvato', approvato_da = public.mia_persona(), approvato_il = now() where id = l_id;
    perform public.registra_accesso('pagamento_uscita', l_id);
end;
$$;

create or replace function public.pagamento_uscita_rifiuta(l_id uuid, il_motivo text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if length(btrim(coalesce(il_motivo, ''))) < 5 then raise exception 'Scrivi il motivo' using errcode = '22023'; end if;
    update public.pagamenti_uscita set stato = 'rifiutato', approvato_da = public.mia_persona(), approvato_il = now(), motivo_rifiuto = btrim(il_motivo)
    where id = l_id and stato = 'da_approvare';
    if not found then raise exception 'Pagamento non trovato o già deciso' using errcode = 'P0002'; end if;
end;
$$;

-- Lo segna pagato la Tesoreria (o l'admin), dopo aver fatto il bonifico in banca.
create or replace function public.pagamento_uscita_paga(l_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare p public.pagamenti_uscita;
begin
    if not (public.e_admin() or public.ha_funzione('tesoreria')) then raise exception 'Lo segna pagato la Tesoreria' using errcode = '42501'; end if;
    select * into p from public.pagamenti_uscita where id = l_id for update;
    if not found or p.stato <> 'approvato' then raise exception 'Pagamento non trovato o non approvato' using errcode = 'P0002'; end if;
    update public.pagamenti_uscita set stato = 'pagato', pagato_da = public.mia_persona(), pagato_il = now() where id = l_id;
    if p.tipo = 'stipendio' and p.origine_id is not null then
        update public.stipendi set stato = 'pagato', pagato_il = now() where id = p.origine_id;
    end if;
    perform public.registra_accesso('pagamento_uscita', l_id);
end;
$$;

do $$
declare f text;
begin
    foreach f in array array[
        'e_paghe()', 'e_paghe_vista()', 'dipendenti_elenco()',
        'dipendente_salva(uuid, text, text, text, text, date, numeric, numeric, text)', 'dipendente_cessa(uuid, date)',
        'turni_elenco(date, date)', 'turno_aggiungi(uuid, date, time, time, text)', 'turno_elimina(uuid)',
        'assenze_elenco()', 'assenza_registra(uuid, text, date, date, text)', 'assenza_decidi(uuid, text)', 'ore_mese(date)',
        'stipendi_elenco(date)', 'stipendi_genera(date)', 'stipendio_modifica(uuid, numeric, numeric)', 'stipendio_approva(uuid)',
        'pagamenti_uscita_elenco()', 'pagamento_uscita_crea(text, text, text, numeric, date)', 'pagamento_uscita_approva(uuid)',
        'pagamento_uscita_rifiuta(uuid, text)', 'pagamento_uscita_paga(uuid)'
    ] loop
        execute format('revoke all on function public.%s from public, anon', f);
        execute format('grant execute on function public.%s to authenticated', f);
    end loop;
end $$;
