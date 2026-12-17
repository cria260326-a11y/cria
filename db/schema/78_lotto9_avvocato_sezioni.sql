-- CRIA — 78 · Lotto 9: le sezioni dell'avvocato.
-- 1) Pratiche evase con quattro esiti: rilascio (sfratto eseguito), saldo (rientrata/pagata), transazione, inesigibile.
-- 2) Documenti legali (contratti, convenzioni…): li carica l'Amministrazione, l'avvocato lascia un parere (ok / da modificare).
-- 3) Pratiche extra (controversie con clienti, fornitori, dipendenti, commerciali, agenzie): le aprono Amministrazione e
--    responsabile legale e le assegnano all'avvocato; l'avvocato aggiunge note e le chiude con un esito.
-- Si può rieseguire.

create or replace function public.sfratto_pratica(la_morosita uuid, l_azione text, la_tappa text default null, la_data date default null, l_esito text default null, la_nota text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare m public.pratiche_morosita; d jsonb; ultima jsonb; io text; s jsonb;
begin
    select * into m from public.pratiche_morosita where id = la_morosita for update;
    if not found or m.chiusa_il is not null or m.stato <> 'passata_al_legale' then
        raise exception 'Pratica non trovata, chiusa o non al legale' using errcode = 'P0002';
    end if;
    d := coalesce(m.dati, '{}'::jsonb);
    ultima := (d -> 'passaggiLegale') -> (jsonb_array_length(d -> 'passaggiLegale') - 1);
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    if not (public.e_admin() or (io is not null and ultima ->> 'avvocatoId' = io)) then
        raise exception 'Questa pratica non è affidata a te' using errcode = '42501';
    end if;
    s := coalesce(d -> 'sfratto', jsonb_build_object('tappe', '[]'::jsonb));
    if l_azione = 'tappa' then
        if la_tappa not in ('intimazione', 'udienza', 'provvedimento', 'accesso') then
            raise exception 'Scegli la tappa' using errcode = '22023';
        end if;
        if la_data is null or la_data > current_date then
            raise exception 'Scrivi la data della tappa, non nel futuro' using errcode = '22023';
        end if;
        s := s || jsonb_build_object('tappe', coalesce(s -> 'tappe', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
            'tappa', la_tappa, 'il', to_char(la_data, 'YYYY-MM-DD'), 'nota', coalesce(btrim(la_nota), ''), 'da', io)));
        update public.pratiche_morosita set dati = d || jsonb_build_object('sfratto', s) where id = la_morosita;
    elsif l_azione = 'chiudi' then
        if l_esito not in ('rilascio', 'saldo', 'transazione', 'inesigibile') then
            raise exception 'Scegli come è finita' using errcode = '22023';
        end if;
        s := s || jsonb_build_object('esito', l_esito, 'chiusoIl', to_char(current_date, 'YYYY-MM-DD'), 'nota', coalesce(btrim(la_nota), ''));
        update public.pratiche_morosita
           set dati = d || jsonb_build_object('sfratto', s), stato = 'chiusa', chiusa_il = current_date, esito = 'sfratto_' || l_esito
         where id = la_morosita;
    else
        raise exception 'Azione sconosciuta' using errcode = '22023';
    end if;
end $$;

create table if not exists public.documenti_legali (
    id           uuid primary key default gen_random_uuid(),
    titolo       text not null,
    tipo         text not null check (tipo in ('contratto', 'convenzione', 'altro')),
    percorso     text not null,
    nome_file    text not null,
    caricato_da  uuid not null references public.persone (id),
    caricato_il  timestamptz not null default now(),
    avvocato_id  uuid references public.persone (id),
    parere       text check (parere in ('ok', 'da_modificare')),
    parere_motivo text,
    parere_da    uuid references public.persone (id),
    parere_il    timestamptz
);
alter table public.documenti_legali enable row level security;

create table if not exists public.pratiche_extra (
    id           uuid primary key default gen_random_uuid(),
    titolo       text not null,
    controparte_tipo text not null check (controparte_tipo in ('cliente', 'fornitore', 'dipendente', 'commerciale', 'agenzia')),
    controparte_nome text not null,
    descrizione  text,
    aperta_da    uuid not null references public.persone (id),
    aperta_il    timestamptz not null default now(),
    avvocato_id  uuid references public.persone (id),
    note         jsonb not null default '[]'::jsonb,
    esito        text check (esito in ('risolta', 'transazione', 'archiviata')),
    chiusa_il    timestamptz
);
alter table public.pratiche_extra enable row level security;
-- Nessuna policy: si legge e si scrive solo con le funzioni qui sotto.

-- L'avvocato legge i file della cartella «legali» del magazzino documenti.
drop policy if exists documenti_leggi_legali on storage.objects;
create policy documenti_leggi_legali on storage.objects for select to authenticated
    using (
        bucket_id = 'documenti'
        and (storage.foldername(name))[1] = 'legali'
        and exists (select 1 from public.ruoli r where r.persona_id = (select public.mia_persona()) and r.ruolo = 'avvocato')
    );

create or replace function public.e_ufficio_legale()
returns boolean language sql stable security definer set search_path = ''
as $$
    select public.e_admin() or public.ha_funzione('resp_legale') or public.ha_funzione('resp_amministrativo') or public.ha_funzione('amministrazione');
$$;

create or replace function public.e_avvocato()
returns boolean language sql stable security definer set search_path = ''
as $$
    select exists (select 1 from public.ruoli r where r.persona_id = public.mia_persona() and r.ruolo = 'avvocato');
$$;

create or replace function public.avvocati_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not public.e_ufficio_legale() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id::text, 'nome', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, ''))) order by p.cognome), '[]'::jsonb)
      from public.persone p join public.ruoli r on r.persona_id = p.id and r.ruolo = 'avvocato');
end;
$$;

create or replace function public.documento_legale_carica(il_titolo text, il_tipo text, il_percorso text, il_nome text, l_avvocato uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare nuovo uuid;
begin
    if not public.e_ufficio_legale() then raise exception 'Lo carica l''Amministrazione' using errcode = '42501'; end if;
    if coalesce(btrim(il_titolo), '') = '' or coalesce(btrim(il_percorso), '') = '' or coalesce(btrim(il_nome), '') = '' then
        raise exception 'Mancano titolo o file' using errcode = '22023';
    end if;
    if il_tipo not in ('contratto', 'convenzione', 'altro') then raise exception 'Scegli il tipo' using errcode = '22023'; end if;
    insert into public.documenti_legali (titolo, tipo, percorso, nome_file, caricato_da, avvocato_id)
    values (btrim(il_titolo), il_tipo, il_percorso, il_nome, public.mia_persona(), l_avvocato) returning id into nuovo;
    return nuovo;
end;
$$;

create or replace function public.documenti_legali_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not (public.e_ufficio_legale() or public.e_avvocato()) then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', d.id::text, 'titolo', d.titolo, 'tipo', d.tipo, 'percorso', d.percorso, 'nomeFile', d.nome_file,
        'il', d.caricato_il, 'parere', d.parere, 'motivo', d.parere_motivo, 'parereIl', d.parere_il,
        'caricatoDa', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = d.caricato_da),
        'parereDa', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = d.parere_da)
    ) order by d.caricato_il desc), '[]'::jsonb)
    from public.documenti_legali d
    where public.e_ufficio_legale() or d.avvocato_id is null or d.avvocato_id = public.mia_persona());
end;
$$;

create or replace function public.documento_legale_parere(il_documento uuid, il_parere text, il_motivo text default null)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if not (public.e_avvocato() or public.e_admin() or public.ha_funzione('resp_legale')) then raise exception 'Il parere lo dà l''avvocato' using errcode = '42501'; end if;
    if il_parere not in ('ok', 'da_modificare') then raise exception 'Scegli il parere' using errcode = '22023'; end if;
    if il_parere = 'da_modificare' and length(btrim(coalesce(il_motivo, ''))) < 5 then raise exception 'Scrivi che cosa va modificato' using errcode = '22023'; end if;
    update public.documenti_legali
       set parere = il_parere, parere_motivo = nullif(btrim(il_motivo), ''), parere_da = public.mia_persona(), parere_il = now()
     where id = il_documento and (avvocato_id is null or avvocato_id = public.mia_persona() or public.e_admin() or public.ha_funzione('resp_legale'));
    if not found then raise exception 'Documento non trovato' using errcode = 'P0002'; end if;
end;
$$;

create or replace function public.pratica_extra_apri(il_titolo text, la_controparte_tipo text, la_controparte_nome text, la_descrizione text default null, l_avvocato uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare nuovo uuid;
begin
    if not public.e_ufficio_legale() then raise exception 'La aprono Amministrazione e responsabile legale' using errcode = '42501'; end if;
    if coalesce(btrim(il_titolo), '') = '' or coalesce(btrim(la_controparte_nome), '') = '' then raise exception 'Mancano titolo o controparte' using errcode = '22023'; end if;
    if la_controparte_tipo not in ('cliente', 'fornitore', 'dipendente', 'commerciale', 'agenzia') then raise exception 'Scegli la controparte' using errcode = '22023'; end if;
    insert into public.pratiche_extra (titolo, controparte_tipo, controparte_nome, descrizione, aperta_da, avvocato_id)
    values (btrim(il_titolo), la_controparte_tipo, btrim(la_controparte_nome), nullif(btrim(la_descrizione), ''), public.mia_persona(), l_avvocato) returning id into nuovo;
    return nuovo;
end;
$$;

create or replace function public.pratiche_extra_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not (public.e_ufficio_legale() or public.e_avvocato()) then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id::text, 'titolo', x.titolo, 'controparteTipo', x.controparte_tipo, 'controparte', x.controparte_nome,
        'descrizione', x.descrizione, 'apertaIl', x.aperta_il, 'note', x.note, 'esito', x.esito, 'chiusaIl', x.chiusa_il,
        'avvocatoId', x.avvocato_id::text,
        'avvocato', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = x.avvocato_id),
        'apertaDa', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = x.aperta_da)
    ) order by x.aperta_il desc), '[]'::jsonb)
    from public.pratiche_extra x
    where public.e_ufficio_legale() or x.avvocato_id = public.mia_persona());
end;
$$;

create or replace function public.pratica_extra_aggiorna(la_pratica uuid, la_nota text default null, l_esito text default null)
returns void language plpgsql security definer set search_path = ''
as $$
declare x public.pratiche_extra;
begin
    select * into x from public.pratiche_extra where id = la_pratica for update;
    if not found or x.chiusa_il is not null then raise exception 'Pratica non trovata o chiusa' using errcode = 'P0002'; end if;
    if not (public.e_admin() or public.ha_funzione('resp_legale') or x.avvocato_id = public.mia_persona()) then
        raise exception 'Questa pratica non è affidata a te' using errcode = '42501';
    end if;
    if l_esito is not null and l_esito not in ('risolta', 'transazione', 'archiviata') then raise exception 'Scegli l''esito' using errcode = '22023'; end if;
    if coalesce(btrim(la_nota), '') = '' and l_esito is null then raise exception 'Scrivi una nota o scegli l''esito' using errcode = '22023'; end if;
    update public.pratiche_extra
       set note = case when coalesce(btrim(la_nota), '') = '' then note else note || jsonb_build_array(jsonb_build_object(
               'il', to_char(now(), 'YYYY-MM-DD"T"HH24:MI'), 'testo', btrim(la_nota),
               'da', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = public.mia_persona()))) end,
           esito = l_esito, chiusa_il = case when l_esito is null then null else now() end
     where id = la_pratica;
end;
$$;

create or replace function public.avvocato_evase()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare io text;
begin
    if not (public.e_avvocato() or public.e_admin() or public.ha_funzione('resp_legale')) then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    return (select coalesce(jsonb_agg(r order by (r ->> 'chiusaIl') desc), '[]'::jsonb) from (
        select jsonb_build_object('tipo', 'morosita', 'id', m.id::text, 'titolo', m.codice, 'importo', m.importo,
               'esito', replace(m.esito::text, 'sfratto_', ''), 'chiusaIl', m.chiusa_il::text) as r
          from public.pratiche_morosita m
         where m.chiusa_il is not null and m.esito::text like 'sfratto\_%'
           and (public.e_admin() or public.ha_funzione('resp_legale')
                or ((m.dati -> 'passaggiLegale') -> (jsonb_array_length(coalesce(m.dati -> 'passaggiLegale', '[]'::jsonb)) - 1)) ->> 'avvocatoId' = io)
        union all
        select jsonb_build_object('tipo', 'extra', 'id', x.id::text, 'titolo', x.titolo, 'controparte', x.controparte_nome,
               'controparteTipo', x.controparte_tipo, 'esito', x.esito, 'chiusaIl', x.chiusa_il::text)
          from public.pratiche_extra x
         where x.chiusa_il is not null and (public.e_admin() or public.ha_funzione('resp_legale') or x.avvocato_id = public.mia_persona())
    ) t);
end;
$$;

revoke all on function public.e_ufficio_legale() from public, anon;
revoke all on function public.e_avvocato() from public, anon;
revoke all on function public.avvocati_elenco() from public, anon;
revoke all on function public.documento_legale_carica(text, text, text, text, uuid) from public, anon;
revoke all on function public.documenti_legali_elenco() from public, anon;
revoke all on function public.documento_legale_parere(uuid, text, text) from public, anon;
revoke all on function public.pratica_extra_apri(text, text, text, text, uuid) from public, anon;
revoke all on function public.pratiche_extra_elenco() from public, anon;
revoke all on function public.pratica_extra_aggiorna(uuid, text, text) from public, anon;
revoke all on function public.avvocato_evase() from public, anon;
grant execute on function public.e_ufficio_legale() to authenticated;
grant execute on function public.e_avvocato() to authenticated;
grant execute on function public.avvocati_elenco() to authenticated;
grant execute on function public.documento_legale_carica(text, text, text, text, uuid) to authenticated;
grant execute on function public.documenti_legali_elenco() to authenticated;
grant execute on function public.documento_legale_parere(uuid, text, text) to authenticated;
grant execute on function public.pratica_extra_apri(text, text, text, text, uuid) to authenticated;
grant execute on function public.pratiche_extra_elenco() to authenticated;
grant execute on function public.pratica_extra_aggiorna(uuid, text, text) to authenticated;
grant execute on function public.avvocato_evase() to authenticated;
