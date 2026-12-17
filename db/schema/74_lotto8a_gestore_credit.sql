-- CRIA — 74 · Lotto 8a: gestore pratiche e credit manager.
-- Il gestore pratiche (funzione istruttoria) segue la pratica dall'apertura alla chiusura: è il titolare della morosità,
-- registra i contatti, chiede il legale e la supervisione dell'avvocato, controlla le ricevute P7 e chiede il parere al credit manager.
-- Il credit manager (funzione gestore_pratica) è lo specialista: propone il piano col suo mandato e risponde alle richieste.
-- Si può rieseguire.


-- L'avvocato a cui la pratica è stata affidata (l'ultimo passaggio al legale deciso), se è chi guarda.
create or replace function public.avvocato_della_pratica(la_morosita uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1 from public.pratiche_morosita m
         where m.id = la_morosita
           and ((m.dati -> 'passaggiLegale') -> (jsonb_array_length(coalesce(m.dati -> 'passaggiLegale', '[]'::jsonb)) - 1)) ->> 'avvocatoId'
               = (select public.id_con_account(p) from public.persone p where p.id = public.mia_persona())
    );
$$;
revoke all on function public.avvocato_della_pratica(uuid) from public, anon;
grant execute on function public.avvocato_della_pratica(uuid) to authenticated;

create or replace function public.registra_contatto(
    la_morosita uuid, il_canale text, l_esito text, la_nota text default null, il_quando timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    nuovo uuid;
begin
    if not (public.e_admin() or (public.ha_funzione('istruttoria') or public.ha_funzione('gestore_pratica')) or public.avvocato_della_pratica(la_morosita)) then
        raise exception 'I contatti li registra il gestore pratiche, il credit manager o l''avvocato della pratica' using errcode = '42501';
    end if;
    insert into public.contatti_morosita (morosita_id, il, canale, esito, nota, da_persona)
    values (la_morosita, coalesce(il_quando, now()), il_canale, l_esito, la_nota, public.mia_persona())
    returning id into nuovo;
    update public.pratiche_morosita
       set primo_contatto_il = coalesce(primo_contatto_il, current_date),
           stato = case when stato = 'aperta' then 'in_contatto' else stato end,
           aggiornato_il = now()
     where id = la_morosita;
    return nuovo;
end;
$$;

create or replace function public.scegli_credit_manager()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    imp jsonb;
    scelto uuid;
begin
    select valore into imp from public.impostazioni where chiave = 'assegnazione_credit_manager';
    if imp ->> 'modo' = 'fisso' and nullif(imp ->> 'gestore', '') is not null then
        select p.id into scelto from public.persone p
          join public.ruoli r on r.persona_id = p.id and r.ruolo = 'interno' and r.funzione = 'istruttoria'
         where coalesce(p.codice_demo, p.id::text) = imp ->> 'gestore';
        if scelto is not null then return scelto; end if;
    end if;
    select r.persona_id into scelto
      from public.ruoli r
     where r.ruolo = 'interno' and r.funzione = 'istruttoria'
     order by (select count(*) from public.pratiche_morosita m where m.gestore_id = r.persona_id and m.chiusa_il is null), r.persona_id
     limit 1;
    return scelto;
end;
$$;

create or replace function public.imposta_assegnazione_credit_manager(il_modo text, il_gestore text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    if not (public.e_admin() or public.ha_funzione('responsabile_operativo')) then
        raise exception 'Lo imposta il Responsabile Clienti' using errcode = '42501';
    end if;
    if il_modo not in ('meno_pratiche', 'fisso') then
        raise exception 'Modo non valido' using errcode = '22023';
    end if;
    if il_modo = 'fisso' and not exists (
        select 1 from public.persone p join public.ruoli r on r.persona_id = p.id and r.ruolo = 'interno' and r.funzione = 'istruttoria'
         where coalesce(p.codice_demo, p.id::text) = il_gestore) then
        raise exception 'Scegli un gestore pratiche' using errcode = '22023';
    end if;
    insert into public.impostazioni (chiave, valore, aggiornato_da, aggiornato_il)
    values ('assegnazione_credit_manager', jsonb_build_object('modo', il_modo, 'gestore', case when il_modo = 'fisso' then il_gestore end), public.mia_persona(), now())
    on conflict (chiave) do update set valore = excluded.valore, aggiornato_da = excluded.aggiornato_da, aggiornato_il = now();
end;
$$;

create or replace function public.chiedi_credit_manager(la_morosita uuid, il_testo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    d jsonb;
    chiusa date;
    io text;
begin
    if not (public.e_admin() or public.ha_funzione('istruttoria') or public.ha_funzione('incassi') or public.ha_funzione('assistenza') or public.ha_funzione('responsabile_operativo')) then
        raise exception 'La richiesta la fa l''operatore che segue il cliente' using errcode = '42501';
    end if;
    if il_testo is null or btrim(il_testo) = '' then
        raise exception 'Scrivi cosa chiedi' using errcode = '22023';
    end if;
    select dati, chiusa_il into d, chiusa from public.pratiche_morosita where id = la_morosita for update;
    if not found or chiusa is not null then
        raise exception 'Pratica non trovata o chiusa' using errcode = 'P0002';
    end if;
    if exists (select 1 from jsonb_array_elements(coalesce(d -> 'richieste', '[]'::jsonb)) x where x ->> 'risposta' is null) then
        raise exception 'C''è già una richiesta in attesa di risposta' using errcode = '23505';
    end if;
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    update public.pratiche_morosita
       set dati = coalesce(dati, '{}'::jsonb) || jsonb_build_object('richieste',
               coalesce(dati -> 'richieste', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                   'id', gen_random_uuid()::text, 'da', io, 'il', to_char(current_date, 'YYYY-MM-DD'),
                   'domanda', btrim(il_testo), 'risposta', null))),
           aggiornato_il = now()
     where id = la_morosita;
end;
$$;

create or replace function public.chiedi_passaggio_legale(la_morosita uuid, il_motivo text, la_nota text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare m public.pratiche_morosita; d jsonb; io text;
begin
    if not (public.e_admin() or (public.ha_funzione('istruttoria') or public.ha_funzione('gestore_pratica'))) then
        raise exception 'Il passaggio lo chiede il gestore pratiche o il credit manager' using errcode = '42501';
    end if;
    select * into m from public.pratiche_morosita where id = la_morosita for update;
    if not found or m.chiusa_il is not null or m.stato = 'passata_al_legale' then
        raise exception 'Pratica non trovata, chiusa o già al legale' using errcode = 'P0002';
    end if;
    d := coalesce(m.dati, '{}'::jsonb);
    if exists (select 1 from jsonb_array_elements(coalesce(d -> 'passaggiLegale', '[]'::jsonb)) x where x ->> 'decisione' is null) then
        raise exception 'C''è già una richiesta in attesa di decisione' using errcode = '23505';
    end if;
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    update public.pratiche_morosita set dati = d || jsonb_build_object('passaggiLegale',
        coalesce(d -> 'passaggiLegale', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
            'motivo', il_motivo, 'nota', coalesce(btrim(la_nota), ''), 'richiestoDa', io,
            'richiestoIl', to_char(current_date, 'YYYY-MM-DD'), 'decisione', null)))
     where id = la_morosita;
end $$;

create or replace function public.chiedi_supervisione_avvocato(la_morosita uuid, la_nota text default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare avv uuid; v uuid;
begin
    if not (public.e_admin() or (public.ha_funzione('istruttoria') or public.ha_funzione('gestore_pratica'))) then raise exception 'Lo chiede il gestore pratiche o il credit manager' using errcode = '42501'; end if;
    if not exists (select 1 from public.pratiche_morosita where id = la_morosita and chiusa_il is null) then
        raise exception 'Pratica non trovata o chiusa' using errcode = 'P0002';
    end if;
    if exists (select 1 from public.supervisioni_avvocato where morosita_id = la_morosita and parere_il is null) then
        raise exception 'Supervisione già richiesta' using errcode = '23505';
    end if;
    select r.persona_id into avv from public.ruoli r where r.ruolo = 'avvocato' order by r.persona_id limit 1;
    insert into public.supervisioni_avvocato (morosita_id, richiesta_da, avvocato_id, nota)
    values (la_morosita, public.mia_persona(), avv, nullif(trim(la_nota), '')) returning id into v;
    return v;
end;
$$;

create or replace function public.p7_coda()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not (public.e_admin() or (public.ha_funzione('istruttoria') or public.ha_funzione('gestore_pratica'))) then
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

create or replace function public.p7_decidi(la_ricevuta uuid, la_decisione text, l_importo numeric, la_data date, il_motivo text)
returns void language plpgsql security definer set search_path = ''
as $$
declare r public.ricevute_p7; inizio date;
begin
    if not (public.e_admin() or (public.ha_funzione('istruttoria') or public.ha_funzione('gestore_pratica'))) then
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

-- Le pratiche di morosità già aperte e assegnate a un credit manager passano al gestore pratiche titolare.
update public.pratiche_morosita m
   set gestore_id = (select p.id from public.persone p where p.codice_demo = 'valeria')
 where m.gestore_id = (select p.id from public.persone p where p.codice_demo = 'giorgio')
   and exists (select 1 from public.persone p where p.codice_demo = 'valeria');
