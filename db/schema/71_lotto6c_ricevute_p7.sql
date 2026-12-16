-- CRIA — 71: P7, lettura automatica della ricevuta mensile.
-- L'inquilino carica la ricevuta; la funzione "p7-leggi-ricevuta" la fa leggere a Claude e chiama p7_esito_lettura.
-- Lettura certa: mese pagato da solo. Dubbia: coda del gestore assegnato (o di qualunque gestore pratica se non c'è). Si può rieseguire.

create table if not exists public.ricevute_p7 (
    id           uuid primary key default gen_random_uuid(),
    persona_id   uuid not null references public.persone (id) on delete cascade,
    mese         text not null check (mese ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    percorso     text not null,
    nome_file    text,
    stato        text not null default 'in_lettura' check (stato in ('in_lettura', 'pagato', 'da_verificare', 'respinta')),
    lettura      jsonb,
    importo      numeric(10, 2) check (importo is null or importo >= 0),
    pagato_il    date,
    giorno       integer check (giorno is null or giorno between 1 and 31),
    automatica   boolean not null default false,
    motivo       text,
    gestore_id   uuid references public.persone (id) on delete set null,
    deciso_da    uuid references public.persone (id) on delete set null,
    deciso_il    timestamptz,
    creata_il    timestamptz not null default now(),
    letta_il     timestamptz,
    unique (persona_id, mese)
);
create index if not exists ricevute_p7_coda_idx on public.ricevute_p7 (stato, gestore_id);
alter table public.ricevute_p7 enable row level security;

-- L'inquilino carica la ricevuta di un mese (una sola per mese, salvo respinta).
create or replace function public.p7_carica_ricevuta(il_mese text, il_percorso text, il_nome text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare io uuid := public.mia_persona(); v uuid; g uuid;
begin
    if io is null then raise exception 'Serve l’accesso' using errcode = '42501'; end if;
    if not exists (select 1 from public.autocandidature a where a.persona_id = io and a.stato not in ('annullata', 'respinta')) then
        raise exception 'Serve un’autocandidatura attiva' using errcode = '42501';
    end if;
    if il_mese !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or il_mese > to_char(current_date, 'YYYY-MM') then
        raise exception 'Mese non valido' using errcode = '22023';
    end if;
    if split_part(coalesce(il_percorso, ''), '/', 1) <> io::text then raise exception 'File non valido' using errcode = '22023'; end if;
    select persona_id into g from public.assegnazioni
     where entita_tipo = 'persona' and entita_id = io and tipo = 'gestore' and al is null order by dal desc limit 1;
    insert into public.ricevute_p7 (persona_id, mese, percorso, nome_file, gestore_id)
    values (io, il_mese, il_percorso, il_nome, g)
    on conflict (persona_id, mese) do update
        set percorso = excluded.percorso, nome_file = excluded.nome_file, stato = 'in_lettura', lettura = null, importo = null,
            pagato_il = null, giorno = null, automatica = false, motivo = null, gestore_id = excluded.gestore_id,
            deciso_da = null, deciso_il = null, creata_il = now(), letta_il = null
        where public.ricevute_p7.stato = 'respinta'
    returning id into v;
    if v is null then raise exception 'Hai già caricato questo mese' using errcode = '22023'; end if;
    return v;
end;
$$;

-- Esito della lettura: lo chiama solo la funzione di lettura (chiave di servizio).
-- lettura = { leggibile, importo, data_pagamento, intestatario, causale, certezza }
create or replace function public.p7_esito_lettura(la_ricevuta uuid, la_lettura jsonb)
returns text language plpgsql security definer set search_path = ''
as $$
declare
    r public.ricevute_p7; p public.persone; l jsonb := coalesce(la_lettura, '{}'::jsonb);
    imp numeric; dt date; cert numeric; nomi text; prec numeric; dubbi text[] := '{}'; inizio date; esito text; gg int;
begin
    select * into r from public.ricevute_p7 where id = la_ricevuta and stato in ('in_lettura', 'da_verificare');
    if r.id is null then return 'ignorata'; end if;
    select * into p from public.persone where id = r.persona_id;
    begin imp := nullif(l ->> 'importo', '')::numeric; exception when others then imp := null; end;
    begin dt := nullif(l ->> 'data_pagamento', '')::date; exception when others then dt := null; end;
    begin cert := coalesce(nullif(l ->> 'certezza', '')::numeric, 0); exception when others then cert := 0; end;
    inizio := (r.mese || '-01')::date;
    if not coalesce((l ->> 'leggibile')::boolean, false) then dubbi := dubbi || 'Ricevuta poco leggibile'; end if;
    if cert < 0.85 then dubbi := dubbi || 'Lettura poco sicura'; end if;
    if imp is null or imp <= 0 then dubbi := dubbi || 'Importo non letto'; end if;
    if dt is null then dubbi := dubbi || 'Data non letta';
    elsif dt < inizio or dt > inizio + interval '45 days' then dubbi := dubbi || 'La data non corrisponde al mese'; end if;
    nomi := lower(coalesce(l ->> 'intestatario', ''));
    if nomi = '' or not (nomi like '%' || lower(coalesce(p.cognome, p.ragione_sociale, '#')) || '%') then
        dubbi := dubbi || 'Il nome non corrisponde';
    end if;
    select importo into prec from public.ricevute_p7
     where persona_id = r.persona_id and stato = 'pagato' and mese < r.mese order by mese desc limit 1;
    if prec is not null and imp is not null and abs(imp - prec) > prec * 0.05 then dubbi := dubbi || 'L’importo cambia rispetto al mese scorso'; end if;

    if array_length(dubbi, 1) is null then
        gg := least(31, (dt - inizio) + 1);
        update public.ricevute_p7 set stato = 'pagato', lettura = l, importo = imp, pagato_il = dt, giorno = gg,
               automatica = true, motivo = null, letta_il = now() where id = r.id;
        esito := 'pagato';
    else
        update public.ricevute_p7 set stato = 'da_verificare', lettura = l, importo = imp, pagato_il = dt,
               motivo = array_to_string(dubbi, '; '), letta_il = now() where id = r.id;
        esito := 'da_verificare';
    end if;
    return esito;
end;
$$;

-- Le ricevute dell'inquilino.
create or replace function public.p7_mie_ricevute()
returns jsonb language sql stable security definer set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object('id', r.id::text, 'mese', r.mese, 'stato', r.stato, 'importo', r.importo,
        'pagatoIl', r.pagato_il, 'motivo', r.motivo, 'automatica', r.automatica) order by r.mese desc), '[]'::jsonb)
    from public.ricevute_p7 r where r.persona_id = public.mia_persona();
$$;

-- La coda del gestore: i casi dubbi suoi (o senza gestore) e le letture rimaste ferme da oltre 15 minuti.
create or replace function public.p7_coda()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not (public.e_admin() or public.ha_funzione('gestore_pratica')) then
        raise exception 'Non autorizzato' using errcode = '42501';
    end if;
    return (select coalesce(jsonb_agg(jsonb_build_object(
        'id', r.id::text, 'mese', r.mese, 'percorso', r.percorso, 'nomeFile', r.nome_file, 'stato', r.stato,
        'motivo', coalesce(r.motivo, case when r.stato = 'in_lettura' then 'Lettura non riuscita' end), 'lettura', r.lettura,
        'cliente', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, p.ragione_sociale, '')), 'creata', r.creata_il
    ) order by r.creata_il), '[]'::jsonb)
    from public.ricevute_p7 r join public.persone p on p.id = r.persona_id
    where (r.stato = 'da_verificare' or (r.stato = 'in_lettura' and r.creata_il < now() - interval '15 minutes'))
      and (r.gestore_id is null or r.gestore_id = public.mia_persona() or public.e_admin()));
end;
$$;

-- Il gestore conferma (anche correggendo importo e data) o respinge.
create or replace function public.p7_decidi(la_ricevuta uuid, la_decisione text, l_importo numeric, la_data date, il_motivo text)
returns void language plpgsql security definer set search_path = ''
as $$
declare r public.ricevute_p7; inizio date;
begin
    if not (public.e_admin() or public.ha_funzione('gestore_pratica')) then
        raise exception 'Non autorizzato' using errcode = '42501';
    end if;
    select * into r from public.ricevute_p7 where id = la_ricevuta and stato in ('da_verificare', 'in_lettura');
    if r.id is null then raise exception 'Ricevuta non in coda' using errcode = '22023'; end if;
    if la_decisione = 'conferma' then
        if coalesce(l_importo, r.importo, 0) <= 0 or coalesce(la_data, r.pagato_il) is null then
            raise exception 'Servono importo e data' using errcode = '22023';
        end if;
        inizio := (r.mese || '-01')::date;
        update public.ricevute_p7 set stato = 'pagato', importo = coalesce(l_importo, importo), pagato_il = coalesce(la_data, pagato_il),
               giorno = least(31, greatest(1, (coalesce(la_data, pagato_il) - inizio) + 1)), automatica = false,
               deciso_da = public.mia_persona(), deciso_il = now() where id = r.id;
    elsif la_decisione = 'respingi' then
        if coalesce(trim(il_motivo), '') = '' then raise exception 'Scrivi il motivo' using errcode = '22023'; end if;
        update public.ricevute_p7 set stato = 'respinta', motivo = trim(il_motivo), deciso_da = public.mia_persona(), deciso_il = now() where id = r.id;
    else
        raise exception 'Decisione non valida' using errcode = '22023';
    end if;
end;
$$;

-- Il semaforo conta anche i mesi pagati dalle ricevute P7.
create or replace function public.semaforo_conduttore(la_persona uuid)
returns text language plpgsql stable security definer set search_path = ''
as $$
declare
    r record; n integer := 0; pagati integer := 0; somma numeric := 0; insoluti integer := 0; nonril integer := 0; media numeric;
begin
    for r in
        select * from (
            select m.mese, m.stato::text as stato, m.giorno,
                   exists (select 1 from public.segnalazioni s where s.contratto_id = m.contratto_id and s.mese = m.mese and s.contestabile and s.tipo::text <> 'non_rilevato') as ancora_contestabile
              from public.canoni_mese m
             where m.contratto_id in (select p.contratto_id from public.posizioni p where p.persona_id = la_persona and p.verso::text = 'conduttore')
            union all
            select v.mese, 'confermato', v.giorno, false from public.ricevute_p7 v where v.persona_id = la_persona and v.stato = 'pagato'
        ) x order by mese desc limit 12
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

revoke all on function public.p7_carica_ricevuta(text, text, text) from public, anon;
revoke all on function public.p7_esito_lettura(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.p7_esito_lettura(uuid, jsonb) to service_role;
revoke all on function public.p7_mie_ricevute() from public, anon;
revoke all on function public.p7_coda() from public, anon;
revoke all on function public.p7_decidi(uuid, text, numeric, date, text) from public, anon;
grant execute on function public.p7_carica_ricevuta(text, text, text) to authenticated;
grant execute on function public.p7_mie_ricevute() to authenticated;
grant execute on function public.p7_coda() to authenticated;
grant execute on function public.p7_decidi(uuid, text, numeric, date, text) to authenticated;
