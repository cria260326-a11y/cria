-- CRIA — 61: dai parametri del prodotto, il bonifico al proprietario e la pratica per il ritardo nascono da soli
-- I parametri stanno nel documento «prodotti» (documenti_sito): bonificoProprietario, giorniRitardoIncasso,
-- indennizzoAnticipato. Ogni giorno, per i contratti dove incassa CRIA:
--   • il canone rientrato e il canone alla scadenza (se la scheda lo dice) fanno nascere il bonifico al proprietario;
--   • il canone in ritardo oltre i giorni impostati apre la pratica per il credit manager (e l'indennizzo, se «subito»).
-- Finché un parametro è vuoto («da decidere») non succede niente. Si può rieseguire.

create or replace function public.parametro_prodotto(il_prodotto text, il_campo text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
    select nullif(contenuto -> 'modifiche' -> il_prodotto ->> il_campo, '')
      from public.documenti_sito where chiave = 'prodotti';
$$;
revoke all on function public.parametro_prodotto(text, text) from public, anon, authenticated;

create or replace function public.prepara_bonifici_canoni()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    k record;
    il_mese text := to_char(current_date, 'YYYY-MM');
    regola text;
    scadenza date;
    commissione numeric;
    quante integer := 0;
begin
    if auth.uid() is not null and not public.e_admin() then
        raise exception 'Lo fa il sistema' using errcode = '42501';
    end if;
    for k in
        select c.id as contratto_id, c.codice, c.canone, c.giorno_scadenza, c.prodotto, pr.percentuale_canone,
               cm.importo_ricevuto, cm.pagato_il, cm.commissione as commissione_mese,
               (select p.persona_id from public.posizioni p where p.contratto_id = c.id and p.verso = 'locatore' and p.al is null order by p.dal desc limit 1) as locatore
          from public.contratti c
          join public.prodotti pr on pr.codice = c.prodotto and pr.incassa = 'cria'
          left join public.canoni_mese cm on cm.contratto_id = c.id and cm.mese = il_mese
    loop
        regola := public.parametro_prodotto(k.prodotto, 'bonificoProprietario');
        continue when regola is null or k.locatore is null;
        scadenza := (il_mese || '-01')::date + (k.giorno_scadenza - 1);
        continue when exists (select 1 from public.bonifici_uscita b where b.tipo = 'canone' and b.contratto_id = k.contratto_id and b.mese = il_mese);
        if (regola = 'dopo_incasso' and coalesce(k.importo_ricevuto, 0) >= k.canone)
           or (regola = 'alla_scadenza' and current_date >= scadenza) then
            commissione := coalesce(k.commissione_mese, round(k.canone * coalesce(k.percentuale_canone, 0) / 100, 2));
            insert into public.bonifici_uscita (tipo, beneficiario_id, contratto_id, mese, importo, causale, termine)
            values ('canone', k.locatore, k.contratto_id, il_mese, greatest(k.canone - commissione, 0.01),
                    'Canone di ' || il_mese || ' · ' || k.codice,
                    case when regola = 'dopo_incasso' then coalesce(k.pagato_il, current_date) + 2 else scadenza + 2 end);
            quante := quante + 1;
        end if;
    end loop;
    return quante;
end;
$$;

create or replace function public.apri_pratiche_ritardo()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    k record;
    il_mese text := to_char(current_date, 'YYYY-MM');
    giorni integer;
    scadenza date;
    pratica uuid;
    gestore uuid;
    quante integer := 0;
begin
    if auth.uid() is not null and not public.e_admin() then
        raise exception 'Lo fa il sistema' using errcode = '42501';
    end if;
    for k in
        select c.id as contratto_id, c.codice, c.canone, c.giorno_scadenza, c.prodotto, pr.garanzia,
               (select p.persona_id from public.posizioni p where p.contratto_id = c.id and p.verso = 'locatore' and p.al is null order by p.dal desc limit 1) as locatore
          from public.contratti c
          join public.prodotti pr on pr.codice = c.prodotto and pr.incassa = 'cria'
         where not exists (select 1 from public.canoni_mese cm where cm.contratto_id = c.id and cm.mese = il_mese and coalesce(cm.importo_ricevuto, 0) >= c.canone)
           and not exists (select 1 from public.pratiche_morosita m where m.contratto_id = c.id and il_mese = any (coalesce(m.mesi, '{}'::text[])))
    loop
        giorni := nullif(public.parametro_prodotto(k.prodotto, 'giorniRitardoIncasso'), '')::integer;
        continue when giorni is null;
        scadenza := (il_mese || '-01')::date + (k.giorno_scadenza - 1);
        continue when current_date - scadenza < giorni;
        gestore := public.scegli_credit_manager();
        insert into public.pratiche_morosita (codice, contratto_id, aperta_il, gestore_id, assegnata_il, stato, mesi, mesi_scoperti, importo)
        values ('mor-' || k.codice || '-' || il_mese, k.contratto_id, current_date, gestore, current_date, 'aperta', array[il_mese], 1, k.canone)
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
            values (pratica, il_mese, k.canone, k.locatore, 'da_disporre');
        end if;
        quante := quante + 1;
    end loop;
    return quante;
end;
$$;

revoke all on function public.prepara_bonifici_canoni() from public, anon;
revoke all on function public.apri_pratiche_ritardo() from public, anon;
grant execute on function public.prepara_bonifici_canoni() to authenticated;
grant execute on function public.apri_pratiche_ritardo() to authenticated;

-- Ogni giorno alle 06:10 UTC.
select cron.schedule('cria-bonifici-canoni', '10 6 * * *', $job$select public.prepara_bonifici_canoni()$job$);
select cron.schedule('cria-pratiche-ritardo', '15 6 * * *', $job$select public.apri_pratiche_ritardo()$job$);
