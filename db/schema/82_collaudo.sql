-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║  CRIA — 82_collaudo.sql                                                  ║
-- ║  Correzioni del collaudo 3 (tre collaudatori: errori e pericoli,         ║
-- ║  collegamenti e funzionamento, verifica finale), in un solo file.        ║
-- ║                                                                          ║
-- ║  Si può rieseguire quante volte si vuole: ogni cosa è create or replace, ║
-- ║  if not exists, drop policy if exists, oppure un revoke/grant.           ║
-- ║  I prerequisiti per installare da zero sono in 38_collaudo_prerequisiti. ║
-- ║                                                                          ║
-- ║  DA VERIFICARE CONTRO IL DATABASE VERO prima di metterlo in produzione:  ║
-- ║  tutte le prove sono state fatte su un Postgres locale con un finto      ║
-- ║  Supabase. Le funzioni qui sotto sostituiscono quelle dei file 41–73:    ║
-- ║  se sul database vero qualcuna è stata cambiata a mano, va confrontata.  ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

-- 0. Quello che le funzioni di questo file usano mentre girano (il resto dei
--    prerequisiti è in 38_collaudo_prerequisiti.sql). Non cambia nulla se c'è già.
alter type public.stato_pagamento add value if not exists 'non_rilevato';

-- 1. Se 50_visibilita.sql si riesegue, abortisce e le tre regole tornano a
--    «tutti gli interni vedono tutto». Le rimettiamo qui, ogni volta.
drop policy if exists pratiche_interni on public.pratiche;
create policy pratiche_interni on public.pratiche for select to authenticated
    using ((select public.puo_vedere('pratiche', 'pratica', id)));
drop policy if exists pratiche_immobili_interni on public.pratiche_immobili;
create policy pratiche_immobili_interni on public.pratiche_immobili for select to authenticated
    using ((select public.puo_vedere('pratiche', 'pratica', pratica_id)));
drop policy if exists documenti_interni on public.documenti;
create policy documenti_interni on public.documenti for select to authenticated
    using ((select public.puo_vedere('documenti', entita_tipo, entita_id)));

-- 2. Funzioni che davano sempre errore 42702 (nome di variabile uguale al nome di colonna).
CREATE OR REPLACE FUNCTION public.apri_pratica(i_dati jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    nuova uuid;
    il_codice text;
    il_prodotto text;
begin
    if public.mia_persona() is null then
        raise exception 'Serve l''accesso' using errcode = '42501';
    end if;
    il_prodotto := i_dati->>'prodotto';
    if not exists (select 1 from public.prodotti where prodotti.codice = il_prodotto and prodotti.attivo) then
        raise exception 'Prodotto non in listino: %', il_prodotto using errcode = '22023';
    end if;
    il_codice := 'PR-' || to_char(now(), 'YYYY') || '-' || lpad((
        select (count(*) + 1)::text from public.pratiche where aperta_il >= date_trunc('year', now())
    ), 4, '0');

    insert into public.pratiche (codice, persona_id, tipo_flusso, prodotto, stato, canone, dati, codice_referente)
    values (il_codice, public.mia_persona(),
            coalesce((i_dati->>'tipoFlusso'), 'AB')::public.tipo_flusso,
            il_prodotto, 'documenti_caricati',
            nullif(i_dati->>'canone', '')::numeric,
            i_dati - 'id' - 'personaId' - 'prodotto' - 'stato' - 'canone',
            i_dati->>'referente')
    returning id into nuova;
    return il_codice;
end;
$function$;

CREATE OR REPLACE FUNCTION public.chiedi_verifica(i_dati jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    nuova uuid;
    il_codice text;
    il_prezzo numeric;
    giorni integer;
begin
    if public.mia_persona() is null then
        raise exception 'Serve l''accesso' using errcode = '42501';
    end if;
    select p.prezzo into il_prezzo from public.prodotti p where p.codice = 'P3';
    giorni := 30;
    il_codice := 'VER-' || to_char(now(), 'YYYYMMDD') || '-' || lpad((
        select (count(*) + 1)::text from public.richieste_verifica where richiesta_il::date = current_date
    ), 3, '0');

    insert into public.richieste_verifica (
        codice, cliente_id, soggetto_nome, soggetto_cognome, soggetto_cf, soggetto_nascita, soggetto_luogo,
        consenso, stato, credito_importo, credito_scade_il, dati
    ) values (
        il_codice, public.mia_persona(),
        i_dati->'soggetto'->>'nome', i_dati->'soggetto'->>'cognome', i_dati->'soggetto'->>'codiceFiscale',
        nullif(i_dati->'soggetto'->>'dataNascita', '')::date, i_dati->'soggetto'->>'luogoNascita',
        coalesce((i_dati->>'consenso')::boolean, true), 'in_corso',
        il_prezzo, current_date + giorni,
        i_dati - 'soggetto' - 'id' - 'personaId' - 'stato'
    ) returning id into nuova;
    return il_codice;
end;
$function$;

CREATE OR REPLACE FUNCTION public.ore_mese(il_mese date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare il_primo date := date_trunc('month', il_mese)::date;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('dipendenteId', x.dipendente_id::text, 'ore', round(x.ore::numeric, 2))), '[]'::jsonb)
        from (select t.dipendente_id, sum(extract(epoch from (t.fine - t.inizio)) / 3600.0) as ore
              from public.turni t
              where t.giorno >= il_primo and t.giorno < (il_primo + interval '1 month')::date
                and not exists (select 1 from public.assenze a where a.dipendente_id = t.dipendente_id and a.stato = 'approvata' and t.giorno between a.dal and a.al)
              group by t.dipendente_id) x);
end;
$function$;

revoke all on function public.apri_pratica(jsonb), public.chiedi_verifica(jsonb) from public, anon;
grant execute on function public.apri_pratica(jsonb), public.chiedi_verifica(jsonb) to authenticated;
revoke all on function public.ore_mese(date) from public, anon;
grant execute on function public.ore_mese(date) to authenticated;

-- 3. segnala_mese:
--    - finestra corretta: «<» e non «<=». Il commento di 43 e il parametro
--      giorni_finestra_copertura dicono che si segnala nel mese stesso entro la
--      scadenza del canone più i giorni previsti; con «<=» il mese in corso era
--      sempre «dentro» e il controllo sul giorno non scattava mai.
--    - data di Roma (il database è in UTC);
--    - un mese che non è ancora cominciato non si segnala «non pagato», e non si
--      segnala un mese prima dell'inizio del contratto o un giorno che non esiste;
--      «pagato» in anticipo resta ammesso come prima (quanto in anticipo: da decidere);
--    - il proprietario non riscrive un mese già confermato dalla banca, contestato,
--      verificato o insoluto.
CREATE OR REPLACE FUNCTION public.segnala_mese(il_contratto uuid, il_mese text, il_tipo text, il_giorno integer DEFAULT NULL::integer, la_nota text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    k public.contratti;
    pagato boolean;
    quando date := (now() at time zone 'Europe/Rome')::date;
    gia public.stato_pagamento;
    dentro_finestra boolean;
    in_franchigia boolean;
    copertura public.stato_copertura;
    garanzia boolean;
begin
    select * into k from public.contratti where id = il_contratto;
    if not found then
        raise exception 'Contratto non trovato' using errcode = 'P0002';
    end if;
    if not (public.e_interno() or public.ho_posizione(il_contratto, 'locatore')) then
        raise exception 'Il mese lo segnala il proprietario' using errcode = '42501';
    end if;
    if il_tipo not in ('pagato', 'non_pagato') then
        raise exception 'Si segnala pagato o non pagato' using errcode = '22023';
    end if;
    if il_mese !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
        raise exception 'Mese scritto male: %', il_mese using errcode = '22023';
    end if;
    pagato := il_tipo = 'pagato';
    -- Un canone «non pagato» di un mese che non è ancora cominciato non esiste; e non si segnala
    -- un mese prima dell'inizio del contratto.
    if not pagato and il_mese > to_char(quando, 'YYYY-MM') then
        raise exception 'Il mese % non è ancora cominciato: non può essere non pagato', il_mese using errcode = '22023';
    end if;
    if il_mese < to_char(k.data_inizio, 'YYYY-MM') then
        raise exception 'Il mese % è prima dell''inizio del contratto', il_mese using errcode = '22023';
    end if;
    if il_giorno is not null and (il_giorno < 1
        or il_giorno > extract(day from ((il_mese || '-01')::date + interval '1 month' - interval '1 day'))::integer) then
        raise exception 'Il giorno % non esiste nel mese %', il_giorno, il_mese using errcode = '22023';
    end if;
    -- Un mese già confermato dalla banca, contestato, verificato o insoluto non si riscrive dal proprietario.
    select cm.stato into gia from public.canoni_mese cm where cm.contratto_id = il_contratto and cm.mese = il_mese;
    if gia in ('confermato', 'verificato', 'contestato', 'insoluto') and not public.e_interno() then
        raise exception 'Il mese % è già chiuso o in verifica: scrivi all''assistenza se va corretto', il_mese using errcode = '42501';
    end if;

    -- La finestra: si segnala nel mese stesso, entro la scadenza del canone
    -- più i giorni previsti. Dopo, il mese entra comunque nello storico
    -- dell'inquilino, ma la copertura di quel mese decade.
    dentro_finestra := to_char(quando, 'YYYY-MM') < il_mese
        or (to_char(quando, 'YYYY-MM') = il_mese
            and extract(day from quando) <= public.parametro('giorno_scadenza_canone') + public.parametro('giorni_finestra_copertura'));
    select coalesce(p.garanzia, false) into garanzia from public.prodotti p where p.codice = k.prodotto;
    in_franchigia := garanzia and k.attivo_dal is not null
                     and il_mese < to_char(k.attivo_dal + (coalesce((select franchigia_mesi from public.prodotti where codice = k.prodotto), 0) || ' months')::interval, 'YYYY-MM');

    insert into public.segnalazioni (contratto_id, mese, tipo, fonte, autore_id, il, tardiva, contestabile)
    values (il_contratto, il_mese, il_tipo::public.tipo_segnalazione,
            case when public.e_interno() then 'cria' else 'locatore' end::public.fonte_segnalazione,
            public.mia_persona(), now(), not dentro_finestra, not pagato);

    insert into public.canoni_mese (contratto_id, mese, importo_atteso, importo_ricevuto, pagato_il, giorno, stato, fonte)
    values (il_contratto, il_mese, k.canone,
            case when pagato then k.canone end,
            case when pagato then (il_mese || '-' || lpad(coalesce(il_giorno, extract(day from quando)::integer)::text, 2, '0'))::date end,
            case when pagato then coalesce(il_giorno, extract(day from quando)::integer) end,
            case when pagato then 'segnalato_pagato' else 'segnalato_non_pagato' end::public.stato_pagamento,
            case when public.e_interno() then 'cria' else 'locatore' end::public.fonte_segnalazione)
    on conflict (contratto_id, mese) do update set
        importo_ricevuto = excluded.importo_ricevuto,
        pagato_il = excluded.pagato_il,
        giorno = excluded.giorno,
        stato = excluded.stato,
        fonte = excluded.fonte,
        aggiornato_il = now();

    if garanzia then
        copertura := case
            when in_franchigia then 'in_franchigia'
            when dentro_finestra then 'attiva'
            else 'decaduta_tardiva' end;
        insert into public.coperture_mese (contratto_id, mese, stato, motivo, segnalata_il)
        values (il_contratto, il_mese, copertura, la_nota, quando)
        on conflict (contratto_id, mese) do update set stato = excluded.stato, segnalata_il = excluded.segnalata_il;
    end if;
end;
$function$;

revoke all on function public.segnala_mese(uuid, text, text, integer, text) from public, anon;
grant execute on function public.segnala_mese(uuid, text, text, integer, text) to authenticated;

-- 4. Il controllo del nome sulla ricevuta: un cognome «%» faceva passare qualunque nome.
CREATE OR REPLACE FUNCTION public.p7_esito_lettura(la_ricevuta uuid, la_lettura jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    if not coalesce((l ->> 'leggibile')::boolean, false) then dubbi := array_append(dubbi, 'Ricevuta poco leggibile'); end if;
    if cert < 0.85 then dubbi := array_append(dubbi, 'Lettura poco sicura'); end if;
    if imp is null or imp <= 0 then dubbi := array_append(dubbi, 'Importo non letto'); end if;
    if dt is null then dubbi := array_append(dubbi, 'Data non letta');
    elsif dt < inizio or dt > inizio + interval '45 days' then dubbi := array_append(dubbi, 'La data non corrisponde al mese'); end if;
    nomi := lower(coalesce(l ->> 'intestatario', ''));
    if nomi = '' or position(lower(coalesce(p.cognome, p.ragione_sociale, '#')) in nomi) = 0 then
        dubbi := array_append(dubbi, 'Il nome non corrisponde');
    end if;
    select importo into prec from public.ricevute_p7
     where persona_id = r.persona_id and stato = 'pagato' and mese < r.mese order by mese desc limit 1;
    if prec is not null and imp is not null and abs(imp - prec) > prec * 0.05 then dubbi := array_append(dubbi, 'L’importo cambia rispetto al mese scorso'); end if;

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
$function$;

revoke all on function public.p7_esito_lettura(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.p7_esito_lettura(uuid, jsonb) to service_role;

-- 5. Importo dell'indennizzo: il canone meno la percentuale di CRIA, solo se CRIA incassa il canone
--    (come già fa il bonifico del canone). Prima dava il canone intero.
--    (Decisione del proprietario: P2 incassa CRIA e l'indennizzo è il 100% del canone netto della
--    percentuale; P1 non ha indennizzo, vedi sezione 8.)
create or replace function public.importo_indennizzo(il_contratto uuid, il_canone numeric)
returns numeric
language sql stable security definer set search_path = ''
as $$
    select greatest(
        coalesce(il_canone, 0) - case when pr.incassa = 'cria'
                                      then round(coalesce(il_canone, 0) * coalesce(pr.percentuale_canone, 0) / 100, 2)
                                      else 0 end,
        0.01)
      from public.contratti c join public.prodotti pr on pr.codice = c.prodotto
     where c.id = il_contratto;
$$;
revoke all on function public.importo_indennizzo(uuid, numeric) from public, anon, authenticated;
grant execute on function public.importo_indennizzo(uuid, numeric) to service_role;

-- Giorno di scadenza: il 31 in un mese di 30 giorni (o il 29/30 a febbraio) cade nell'ultimo giorno del mese.
create or replace function public.scadenza_del_mese(il_mese text, il_giorno integer)
returns date
language sql immutable set search_path = ''
as $$
    select (il_mese || '-01')::date
         + (least(il_giorno, extract(day from ((il_mese || '-01')::date + interval '1 month' - interval '1 day'))::integer) - 1);
$$;
revoke all on function public.scadenza_del_mese(text, integer) from public, anon;
grant execute on function public.scadenza_del_mese(text, integer) to authenticated, service_role;

-- 6. Bonifici del canone: due esecuzioni insieme facevano due bonifici per contratto.
--    Ora c'è un blocco (si aspettano) e un indice che lo impedisce comunque.
--    Non si pagano contratti conclusi o fuori dal periodo.
do $$
begin
    if not exists (select 1 from public.bonifici_uscita where tipo = 'canone' and contratto_id is not null and mese is not null
                    group by contratto_id, mese having count(*) > 1) then
        create unique index if not exists bonifici_canone_unico
            on public.bonifici_uscita (contratto_id, mese) where tipo = 'canone';
    else
        raise notice 'Ci sono già bonifici del canone doppi: l''indice bonifici_canone_unico non è stato creato, vanno sistemati a mano.';
    end if;
end $$;

create or replace function public.prepara_bonifici_canoni()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    k record;
    oggi date := (now() at time zone 'Europe/Rome')::date;
    il_mese text := to_char((now() at time zone 'Europe/Rome')::date, 'YYYY-MM');
    regola text;
    scadenza date;
    commissione numeric;
    quante integer := 0;
begin
    if auth.uid() is not null and not public.e_admin() then
        raise exception 'Lo fa il sistema' using errcode = '42501';
    end if;
    perform pg_advisory_xact_lock(hashtext('cria:prepara_bonifici_canoni'));
    for k in
        select c.id as contratto_id, c.codice, c.canone, c.giorno_scadenza, c.prodotto, pr.percentuale_canone,
               cm.importo_ricevuto, cm.pagato_il, cm.commissione as commissione_mese,
               (select p.persona_id from public.posizioni p where p.contratto_id = c.id and p.verso = 'locatore' and p.al is null order by p.dal desc limit 1) as locatore
          from public.contratti c
          join public.prodotti pr on pr.codice = c.prodotto and pr.incassa = 'cria'
          left join public.canoni_mese cm on cm.contratto_id = c.id and cm.mese = il_mese
         where c.stato <> 'concluso'
           and c.data_inizio <= (il_mese || '-01')::date + interval '1 month' - interval '1 day'
           and (c.data_fine is null or c.data_fine >= (il_mese || '-01')::date)
    loop
        regola := public.parametro_prodotto(k.prodotto, 'bonificoProprietario');
        continue when regola is null or k.locatore is null;
        scadenza := public.scadenza_del_mese(il_mese, k.giorno_scadenza);
        continue when exists (select 1 from public.bonifici_uscita b where b.tipo = 'canone' and b.contratto_id = k.contratto_id and b.mese = il_mese);
        -- Decisione del titolare (fase E, punto 1): il proprietario riceve UNA SOLA VOLTA per ogni
        -- mese il canone meno la percentuale — bonifico se il mese è pagato, indennizzo se non
        -- pagato. Se per questo contratto e mese c'è già un indennizzo, quello che CRIA recupera
        -- poi dall'inquilino (pagamento tardivo intero o a rate) resta a CRIA: il mese si salta.
        continue when exists (select 1 from public.indennizzi i
                                join public.pratiche_morosita pm on pm.id = i.morosita_id
                               where pm.contratto_id = k.contratto_id and i.mese = il_mese);
        if (regola = 'dopo_incasso' and coalesce(k.importo_ricevuto, 0) >= k.canone)
           or (regola = 'alla_scadenza' and oggi >= scadenza) then
            commissione := coalesce(k.commissione_mese, round(k.canone * coalesce(k.percentuale_canone, 0) / 100, 2));
            insert into public.bonifici_uscita (tipo, beneficiario_id, contratto_id, mese, importo, causale, termine)
            values ('canone', k.locatore, k.contratto_id, il_mese, greatest(k.canone - commissione, 0.01),
                    'Canone di ' || il_mese || ' · ' || k.codice,
                    case when regola = 'dopo_incasso' then coalesce(k.pagato_il, oggi) + 2 else scadenza + 2 end);
            quante := quante + 1;
        end if;
    end loop;
    return quante;
end;
$$;
revoke all on function public.prepara_bonifici_canoni() from public, anon;
grant execute on function public.prepara_bonifici_canoni() to authenticated, service_role;

-- 7. Chiusura dei mesi non segnalati: due esecuzioni insieme raddoppiavano segnalazioni e notifiche.
--    Non si chiudono i contratti dove incassa CRIA (non devono segnalare nulla) né quelli conclusi o fuori periodo.
create or replace function public.chiudi_mesi_non_rilevati(il_mese text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    quanti integer := 0;
    k record;
    loc uuid;
begin
    if il_mese !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
        raise exception 'Mese scritto male: %', il_mese using errcode = '22023';
    end if;
    perform pg_advisory_xact_lock(hashtext('cria:chiudi_mesi_non_rilevati:' || il_mese));
    for k in
        select c.id, c.codice, c.canone from public.contratti c
        where c.stato <> 'concluso'
          -- Dove incassa CRIA il dato viene dal conto (32_ciclo_mensile.sql), non dalla segnalazione del
          -- proprietario: lì «non rilevato» sarebbe sbagliato, e sovrascriverebbe un mese già «insoluto».
          and not exists (select 1 from public.prodotti pr where pr.codice = c.prodotto and pr.incassa = 'cria')
          and c.data_inizio <= (il_mese || '-01')::date + interval '1 month' - interval '1 day'
          and (c.data_fine is null or c.data_fine >= (il_mese || '-01')::date)
          and not exists (select 1 from public.segnalazioni s where s.contratto_id = c.id and s.mese = il_mese)
    loop
        insert into public.segnalazioni (contratto_id, mese, tipo, fonte, il, contestabile)
        values (k.id, il_mese, 'non_rilevato', 'automatica', now(), false);
        insert into public.canoni_mese (contratto_id, mese, importo_atteso, stato, fonte)
        values (k.id, il_mese, k.canone, 'non_rilevato', 'automatica')
        on conflict (contratto_id, mese) do update set stato = 'non_rilevato', fonte = 'automatica', aggiornato_il = now();
        insert into public.coperture_mese (contratto_id, mese, stato, motivo)
        values (k.id, il_mese, 'decaduta_mancata_segnalazione', 'Nessuna segnalazione entro la chiusura del mese')
        on conflict (contratto_id, mese) do update set stato = 'decaduta_mancata_segnalazione';
        select p.persona_id into loc from public.posizioni p
         where p.contratto_id = k.id and p.verso = 'locatore' and p.al is null order by p.dal desc limit 1;
        if loc is not null then
            insert into public.notifiche (destinatario_id, canale, tipo, titolo, testo, link, entita_tipo, entita_id)
            values (loc, 'in_app', 'conferma_canone',
                    'Ci confermi che il canone è arrivato?',
                    'Per il mese ' || il_mese || ' non è arrivata nessuna segnalazione. Se non risponde nulla, il mese vale come pagato e non è coperto dalla garanzia. Se il canone non è arrivato, segnalalo ora.',
                    null, 'contratto', k.id);
        end if;
        quanti := quanti + 1;
    end loop;
    return quanti;
end;
$$;
revoke all on function public.chiudi_mesi_non_rilevati(text) from public, anon, authenticated;
grant execute on function public.chiudi_mesi_non_rilevati(text) to service_role;

-- 8. Pratiche di morosità: indennizzo solo dove CRIA incassa il canone (P2) e netto della percentuale
--    (decisione del proprietario: P1 nessun indennizzo, solo gestione della morosità), niente contratti
--    conclusi o fuori periodo, data di Roma, giorno di scadenza limitato all'ultimo del mese.
create or replace function public.apri_pratiche_ritardo()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    k record;
    oggi date := (now() at time zone 'Europe/Rome')::date;
    il_mese text := to_char((now() at time zone 'Europe/Rome')::date, 'YYYY-MM');
    giorni integer;
    scadenza date;
    pratica uuid;
    gestore uuid;
    quante integer := 0;
begin
    if auth.uid() is not null and not public.e_admin() then
        raise exception 'Lo fa il sistema' using errcode = '42501';
    end if;
    perform pg_advisory_xact_lock(hashtext('cria:apri_pratiche_ritardo'));
    for k in
        select c.id as contratto_id, c.codice, c.canone, c.giorno_scadenza, c.prodotto, pr.garanzia,
               (select p.persona_id from public.posizioni p where p.contratto_id = c.id and p.verso = 'locatore' and p.al is null order by p.dal desc limit 1) as locatore
          from public.contratti c
          join public.prodotti pr on pr.codice = c.prodotto and pr.incassa = 'cria'
         where c.stato <> 'concluso'
           and c.data_inizio <= (il_mese || '-01')::date + interval '1 month' - interval '1 day'
           and (c.data_fine is null or c.data_fine >= (il_mese || '-01')::date)
           and not exists (select 1 from public.canoni_mese cm where cm.contratto_id = c.id and cm.mese = il_mese and coalesce(cm.importo_ricevuto, 0) >= c.canone)
           and not exists (select 1 from public.pratiche_morosita m where m.contratto_id = c.id and il_mese = any (coalesce(m.mesi, '{}'::text[])))
    loop
        giorni := nullif(public.parametro_prodotto(k.prodotto, 'giorniRitardoIncasso'), '')::integer;
        continue when giorni is null;
        scadenza := public.scadenza_del_mese(il_mese, k.giorno_scadenza);
        continue when oggi - scadenza < giorni;
        gestore := public.scegli_credit_manager();
        insert into public.pratiche_morosita (codice, contratto_id, aperta_il, gestore_id, assegnata_il, stato, mesi, mesi_scoperti, importo)
        values ('mor-' || k.codice || '-' || il_mese, k.contratto_id, oggi, gestore, oggi, 'aperta', array[il_mese], 1, k.canone)
        on conflict (codice) do nothing
        returning id into pratica;
        continue when pratica is null;
        update public.canoni_mese set stato = 'insoluto', aggiornato_il = now() where contratto_id = k.contratto_id and mese = il_mese;
        if gestore is not null then
            insert into public.assegnazioni (entita_tipo, entita_id, persona_id, tipo, motivo)
            values ('morosita', pratica, gestore, 'gestore', 'Canone in ritardo: passaggio automatico al credit manager');
        end if;
        if k.garanzia and public.parametro_prodotto(k.prodotto, 'indennizzoAnticipato') = 'subito' and k.locatore is not null then
            insert into public.indennizzi (morosita_id, mese, importo, beneficiario_id, stato)
            values (pratica, il_mese, public.importo_indennizzo(k.contratto_id, k.canone), k.locatore, 'da_disporre');
        end if;
        quante := quante + 1;
    end loop;
    return quante;
end;
$$;
revoke all on function public.apri_pratiche_ritardo() from public, anon;
grant execute on function public.apri_pratiche_ritardo() to authenticated, service_role;

create or replace function public.chiudi_mese_morosita(il_mese text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    k record;
    oggi date := (now() at time zone 'Europe/Rome')::date;
    pratica uuid;
    gestore uuid;
    quante integer := 0;
begin
    if auth.uid() is not null and not public.e_admin() then
        raise exception 'La chiusura del mese la fa il sistema' using errcode = '42501';
    end if;
    if il_mese !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
        raise exception 'Mese scritto male: %', il_mese using errcode = '22023';
    end if;
    perform pg_advisory_xact_lock(hashtext('cria:chiudi_mese_morosita:' || il_mese));
    for k in
        select c.id as contratto_id, c.codice, c.canone, cm.importo_atteso, pr.incassa,
               (select cp.stato from public.coperture_mese cp where cp.contratto_id = c.id and cp.mese = il_mese) as copertura,
               (select p.persona_id from public.posizioni p where p.contratto_id = c.id and p.verso = 'locatore' and p.al is null order by p.dal desc limit 1) as locatore
          from public.canoni_mese cm
          join public.contratti c on c.id = cm.contratto_id
          join public.prodotti pr on pr.codice = c.prodotto and pr.garanzia
         where cm.mese = il_mese
           and cm.stato in ('segnalato_non_pagato', 'insoluto')
           and not exists (select 1 from public.contestazioni x where x.contratto_id = c.id and x.mese = il_mese and x.chiusa_il is null)
           and not exists (select 1 from public.pratiche_morosita m where m.contratto_id = c.id and il_mese = any (coalesce(m.mesi, '{}'::text[])))
    loop
        gestore := public.scegli_credit_manager();
        insert into public.pratiche_morosita (codice, contratto_id, aperta_il, gestore_id, assegnata_il, stato, mesi, mesi_scoperti, importo)
        values ('mor-' || k.codice || '-' || il_mese, k.contratto_id, oggi, gestore, oggi, 'aperta', array[il_mese], 1, coalesce(k.importo_atteso, k.canone))
        on conflict (codice) do nothing
        returning id into pratica;
        if pratica is null then continue; end if;
        update public.canoni_mese set stato = 'insoluto', aggiornato_il = now() where contratto_id = k.contratto_id and mese = il_mese;
        if gestore is not null then
            insert into public.assegnazioni (entita_tipo, entita_id, persona_id, tipo, motivo)
            values ('morosita', pratica, gestore, 'gestore', 'Chiusura del mese: assegnazione automatica');
        end if;
        -- L'indennizzo c'è solo dove CRIA incassa il canone (P2): negli altri prodotti con garanzia
        -- (P1) la pratica di morosità si apre e la segue il credit manager, ma non c'è indennizzo.
        if k.copertura = 'attiva' and k.incassa = 'cria' and k.locatore is not null then
            insert into public.indennizzi (morosita_id, mese, importo, beneficiario_id, stato)
            values (pratica, il_mese, public.importo_indennizzo(k.contratto_id, coalesce(k.importo_atteso, k.canone)), k.locatore, 'da_disporre');
        end if;
        quante := quante + 1;
    end loop;
    return quante;
end;
$$;
revoke all on function public.chiudi_mese_morosita(text) from public, anon;
grant execute on function public.chiudi_mese_morosita(text) to authenticated, service_role;

-- 9. Presa di un'agenzia con un'email cambiata a mano: chi si è cambiato l'email da solo
--    (registro persone_modifiche) non si collega a un'agenzia solo perché l'email coincide.
create or replace function public.email_mai_cambiata_da_se(la_persona uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
    select not exists (select 1 from public.persone_modifiche m
                        where m.persona_id = la_persona and m.campo = 'email' and m.da_persona = la_persona);
$$;
revoke all on function public.email_mai_cambiata_da_se(uuid) from public, anon, authenticated;
grant execute on function public.email_mai_cambiata_da_se(uuid) to service_role;

create or replace function public.agenzia_collega()
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare io uuid := public.mia_persona(); a uuid;
begin
    if io is null then return false; end if;
    select id into a from public.agenzie
     where stato = 'attiva'
       and (persona_id = io
            or (persona_id is null
                and lower(email) = (select lower(email) from public.persone where id = io)
                and public.email_mai_cambiata_da_se(io)))
     limit 1;
    if a is null then return false; end if;
    perform public.agenzia_collega_persona(a);
    return true;
end;
$$;
revoke all on function public.agenzia_collega() from public, anon;
grant execute on function public.agenzia_collega() to authenticated, service_role;

create or replace function public.agenzia_collega_persona(l_agenzia uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare p uuid;
begin
    select id into p from public.persone
     where lower(email) = (select lower(email) from public.agenzie where id = l_agenzia)
       and utente_id is not null
       and public.email_mai_cambiata_da_se(id)
     limit 1;
    if p is null then return; end if;
    update public.agenzie set persona_id = p where id = l_agenzia and persona_id is null;
    insert into public.ruoli (persona_id, ruolo) values (p, 'agenzia') on conflict do nothing;
end;
$$;
revoke all on function public.agenzia_collega_persona(uuid) from public, anon, authenticated;
grant execute on function public.agenzia_collega_persona(uuid) to service_role;

-- 10. registra_documento: «la_persona» (di chi è il documento) la sceglie solo il personale interno.
create or replace function public.registra_documento(l_entita text, l_id uuid, il_tipo text, il_nome text, il_percorso text, il_mime text default null, la_dimensione bigint default null, la_persona uuid default null, sensibile boolean default false)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    nuovo uuid;
    di_chi uuid;
begin
    if not public.posso_sul_documento(l_entita, l_id) then
        raise exception 'Questo documento non si può caricare qui' using errcode = '42501';
    end if;
    if la_persona is not null and la_persona is distinct from public.mia_persona() and not public.e_interno() then
        raise exception 'Il documento si carica a proprio nome' using errcode = '42501';
    end if;
    di_chi := coalesce(la_persona, case when l_entita = 'persona' then l_id else public.mia_persona() end);
    insert into public.documenti (persona_id, entita_tipo, entita_id, tipo, nome_file, percorso, mime, dimensione,
                                  stato, caricato_da, sensibile)
    values (di_chi, l_entita, l_id, il_tipo, il_nome, il_percorso, il_mime, la_dimensione,
            'in_attesa', public.mia_persona(), sensibile)
    returning id into nuovo;
    return nuovo;
end;
$$;
revoke all on function public.registra_documento(text, uuid, text, text, text, text, bigint, uuid, boolean) from public, anon;
grant execute on function public.registra_documento(text, uuid, text, text, text, text, bigint, uuid, boolean) to authenticated;

-- 11. Funzioni di aiuto che chiunque, con un id, poteva chiamare da solo: restano per le altre funzioni.
do $$
declare f text;
begin
    foreach f in array array['public.mesi_del_contratto(uuid)', 'public.parte_del_contratto(uuid, public.verso_posizione)',
                             'public.referenze_dell_autocandidatura(uuid)'] loop
        if to_regprocedure(f) is not null then
            execute format('revoke execute on function %s from authenticated', f);
        end if;
    end loop;
end $$;

-- 12. File: la cartella legali/ è dell'ufficio legale (e dell'avvocato in sola lettura, policy a parte);
--     gli altri interni (marketing, IT, incassi…) non leggono, non caricano e non cancellano più i file di tutti.
drop policy if exists documenti_leggi on storage.objects;
create policy documenti_leggi on storage.objects for select to authenticated
    using (bucket_id = 'documenti' and (
        (storage.foldername(name))[1] = (select public.mia_persona())::text
        or (coalesce((storage.foldername(name))[1], '') <> 'legali' and (select public.e_interno()))
        or (coalesce((storage.foldername(name))[1], '') = 'legali' and (select public.e_ufficio_legale()))
    ));
drop policy if exists documenti_carica on storage.objects;
create policy documenti_carica on storage.objects for insert to authenticated
    with check (bucket_id = 'documenti' and (
        (storage.foldername(name))[1] = (select public.mia_persona())::text
        or (coalesce((storage.foldername(name))[1], '') <> 'legali' and (select public.e_interno()))
        or (coalesce((storage.foldername(name))[1], '') = 'legali' and (select public.e_ufficio_legale()))
    ));
drop policy if exists documenti_togli on storage.objects;
create policy documenti_togli on storage.objects for delete to authenticated
    using (bucket_id = 'documenti' and (
        (coalesce((storage.foldername(name))[1], '') <> 'legali' and (select public.e_interno()))
        or (coalesce((storage.foldername(name))[1], '') = 'legali' and (select public.e_ufficio_legale()))
    ));

-- 13. Listino: provvigione, compenso dell'avvocato e dati bancari non li legge ogni utente collegato.
--     (Il pannello non legge la tabella direttamente; le funzioni interne girano con i permessi del proprietario.)
revoke select on public.prodotti from authenticated;
grant select (codice, nome, descrizione, per_cliente, modello_prezzo, percentuale_canone, prezzo, prezzo_annuo,
              prezzo_mensile, quota_app_annua, quota_iscrizione, garanzia, franchigia_mesi, incassa, funzionalita,
              attivo, ordine, creato_il, aggiornato_il)
    on public.prodotti to authenticated;

-- 14. Permessi larghi sulle tabelle: con i permessi standard di Supabase anon e authenticated
--     ricevono tutto (anche TRUNCATE). Si tolgono: le regole di riga proteggono solo select/insert/update/delete.
--     Le scritture del pannello passano dalle funzioni; fa eccezione testi_sito (permessi per colonna, a parte).
do $$
declare t record;
begin
    for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
              where n.nspname = 'public' and c.relkind in ('r', 'p') loop
        execute format('revoke all on public.%I from anon', t.relname);
        execute format('revoke truncate, references, trigger on public.%I from authenticated', t.relname);
        if t.relname <> 'testi_sito' then
            execute format('revoke insert, update, delete on public.%I from authenticated', t.relname);
        else
            execute format('revoke delete on public.%I from authenticated', t.relname);
        end if;
    end loop;
end $$;

-- 15. Due persone per pagare: se un amministratore non ha la scheda persona, «io» è vuoto e il controllo
--     «chi dispone non autorizza» passava (NULL = NULL non è vero). Ora si controlla anche sulla tabella.
create or replace function public.due_persone_per_autorizzare()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    if new.stato = 'autorizzato' and old.stato is distinct from new.stato
       and (new.disposto_da is null or new.autorizzato_da is null or new.disposto_da = new.autorizzato_da) then
        raise exception 'Servono due persone diverse, entrambe con la loro scheda: una dispone, l''altra autorizza' using errcode = '42501';
    end if;
    return new;
end;
$$;
drop trigger if exists bonifici_due_persone_trg on public.bonifici_uscita;
create trigger bonifici_due_persone_trg before update on public.bonifici_uscita
    for each row execute function public.due_persone_per_autorizzare();
drop trigger if exists indennizzi_due_persone_trg on public.indennizzi;
create trigger indennizzi_due_persone_trg before update on public.indennizzi
    for each row execute function public.due_persone_per_autorizzare();

-- 16. Piano di rientro: 55_lotto5c_dilazione_richieste.sql decide che la dilazione del credit manager
--     «nasce già approvata, senza seconda firma» (approvato_da = proposto_da, nello stesso istante), ma il
--     vincolo di 33_garanzia.sql chiedeva sempre due persone diverse: ogni piano dava errore.
--     Il vincolo resta per l'approvazione fatta dopo (approva_piano): due persone, e in un momento diverso.
alter table public.piani_rientro drop constraint if exists piani_due_persone;
alter table public.piani_rientro add constraint piani_due_persone check (
    approvato_da is null or proposto_da is null or approvato_da <> proposto_da or approvato_il = proposto_il
);

-- 17. Lavori programmati: NON creati da questo file.
--     I due lavori che qui erano solo dedotti nei commenti — «cria-chiusura-mese» (il 12 alle
--     00:30 UTC, prima di cria-apertura-pratiche delle 00:40) e «cria-cancella-documenti»
--     (ogni notte alle 03:00) — sono stati CONFERMATI dal titolare (fase E) e li programma
--     83_decisioni.sql. Sul database vero si controlla con:
--       select jobname, schedule, command from cron.job;
