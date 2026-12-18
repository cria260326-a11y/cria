-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║  CRIA — 86_area_legale.sql                                               ║
-- ║  Decisioni del titolare sull'area legale (fase H). Si può rieseguire.     ║
-- ╚══════════════════════════════════════════════════════════════════════════╝
--
-- 1. SCELTA DELL'AVVOCATO. L'admin sceglie il responsabile dell'area legale
--    (funzione interna 'resp_legale'); il responsabile legale (o l'admin)
--    sceglie l'avvocato per ogni pratica. Niente più «il primo avvocato in
--    elenco»: decidi_passaggio_legale e chiedi_supervisione_avvocato prendono
--    l'avvocato come parametro. Una pratica già al legale si può RIASSEGNARE a un
--    altro avvocato o RITIRARE dall'avvocato (torna al gestore), sempre con un
--    motivo che resta nello storico dati.passaggiLegale.
-- 2. CONTATTI. L'avvocato vede tutti i dati delle parti (nome, telefono, email,
--    indirizzo, codice fiscale, nascita, dati della società) SOLO dei contratti
--    delle pratiche affidate a lui.
-- 3. COLORE. Una pratica affidata resta all'avvocato qualunque sia il colore
--    (anche rimesso a mano da rosso a giallo) finché il responsabile legale non
--    la riassegna o la ritira: nel database l'affidamento non dipende dal colore.

-- ─── L'avvocato scelto ───────────────────────────────────────────────────────
-- Si può indicare con l'id della persona (uuid) o con il suo identificativo nel
-- pannello (id_con_account: codice demo o uuid). Deve avere il ruolo 'avvocato'.
create or replace function public.avvocato_scelto(l_avvocato text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare trovato uuid;
begin
    if nullif(btrim(coalesce(l_avvocato, '')), '') is null then
        raise exception 'Scegli l''avvocato' using errcode = '22023';
    end if;
    select p.id into trovato
      from public.persone p
     where p.id::text = btrim(l_avvocato) or public.id_con_account(p) = btrim(l_avvocato)
     limit 1;
    if trovato is null then
        raise exception 'Avvocato non trovato' using errcode = 'P0002';
    end if;
    if not exists (select 1 from public.ruoli r where r.persona_id = trovato and r.ruolo = 'avvocato') then
        raise exception 'La persona scelta non è un avvocato' using errcode = '22023';
    end if;
    return trovato;
end;
$$;
revoke all on function public.avvocato_scelto(text) from public, anon, authenticated;

-- Lo stato a cui torna una pratica ritirata dall'avvocato.
create or replace function public.stato_senza_legale(la_morosita uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
    select case
        when exists (select 1 from public.piani_rientro pi where pi.morosita_id = la_morosita
                      and pi.stato in ('approvato', 'attivo') and pi.sostituito_il is null) then 'piano_attivo'
        when exists (select 1 from public.piani_rientro pi where pi.morosita_id = la_morosita
                      and pi.stato = 'proposto' and pi.sostituito_il is null) then 'piano_proposto'
        when (select m.primo_contatto_il from public.pratiche_morosita m where m.id = la_morosita) is not null then 'in_contatto'
        else 'aperta'
    end;
$$;
revoke all on function public.stato_senza_legale(uuid) from public, anon, authenticated;

-- L'elenco degli avvocati ora porta anche «codice» (l'identificativo usato in
-- passaggiLegale.avvocatoId e nel pannello). «id» resta l'uuid, come prima.
create or replace function public.avvocati_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not public.e_ufficio_legale() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id::text, 'codice', coalesce(public.id_con_account(p), p.id::text),
                                                          'nome', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, ''))) order by p.cognome), '[]'::jsonb)
      from public.persone p join public.ruoli r on r.persona_id = p.id and r.ruolo = 'avvocato');
end;
$$;
revoke all on function public.avvocati_elenco() from public, anon;
grant execute on function public.avvocati_elenco() to authenticated;

-- ─── Decidere il passaggio al legale, scegliendo l'avvocato ─────────────────
-- Un parametro in più: la versione vecchia (che prendeva il primo in elenco) si toglie.
drop function if exists public.decidi_passaggio_legale(uuid, text, text, text);
create or replace function public.decidi_passaggio_legale(la_morosita uuid, la_decisione text, la_nota text default null,
                                                          il_motivo text default null, l_avvocato text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare m public.pratiche_morosita; d jsonb; arr jsonb; ultima jsonb; io text; avv_id uuid; avv text;
begin
    if not (public.e_admin() or public.ha_funzione('resp_legale')) then
        raise exception 'Decide il responsabile legale' using errcode = '42501';
    end if;
    if la_decisione not in ('passata', 'respinta') then
        raise exception 'Passata o respinta?' using errcode = '22023';
    end if;
    if la_decisione = 'respinta' and (la_nota is null or btrim(la_nota) = '') then
        raise exception 'Scrivi perché la pratica resta al gestore' using errcode = '22023';
    end if;
    if la_decisione = 'passata' then
        if nullif(btrim(coalesce(l_avvocato, '')), '') is null then
            raise exception 'Scegli l''avvocato a cui affidare la pratica' using errcode = '22023';
        end if;
        avv_id := public.avvocato_scelto(l_avvocato);
        select public.id_con_account(p) into avv from public.persone p where p.id = avv_id;
        avv := coalesce(avv, avv_id::text);
    end if;
    select * into m from public.pratiche_morosita where id = la_morosita for update;
    if not found or m.chiusa_il is not null or m.stato = 'passata_al_legale' then
        raise exception 'Pratica non trovata, chiusa o già al legale' using errcode = 'P0002';
    end if;
    d := coalesce(m.dati, '{}'::jsonb);
    arr := coalesce(d -> 'passaggiLegale', '[]'::jsonb);
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    if jsonb_array_length(arr) > 0 and (arr -> (jsonb_array_length(arr) - 1)) ->> 'decisione' is null then
        ultima := arr -> (jsonb_array_length(arr) - 1);
        arr := arr - (jsonb_array_length(arr) - 1);
    else
        ultima := jsonb_build_object('motivo', il_motivo, 'nota', '', 'richiestoDa', io, 'richiestoIl', to_char(current_date, 'YYYY-MM-DD'));
    end if;
    arr := arr || jsonb_build_array(ultima || jsonb_build_object(
        'decisione', la_decisione, 'decisoDa', io, 'decisoIl', to_char(current_date, 'YYYY-MM-DD'),
        'notaDecisione', coalesce(btrim(la_nota), ''),
        'avvocatoId', case when la_decisione = 'passata' then avv end,
        'statoPrima', case when la_decisione = 'passata' then m.stato end));
    update public.pratiche_morosita
       set dati = d || jsonb_build_object('passaggiLegale', arr),
           stato = case when la_decisione = 'passata' then 'passata_al_legale' else stato end
     where id = la_morosita;
end $$;
revoke all on function public.decidi_passaggio_legale(uuid, text, text, text, text) from public, anon;
grant execute on function public.decidi_passaggio_legale(uuid, text, text, text, text) to authenticated;

-- ─── Riassegnare a un altro avvocato ─────────────────────────────────────────
create or replace function public.riassegna_pratica_avvocato(la_morosita uuid, l_avvocato text, il_motivo text)
returns void language plpgsql security definer set search_path = '' as $$
declare m public.pratiche_morosita; d jsonb; arr jsonb; ultima jsonb; io text; avv_id uuid; avv text;
begin
    if not (public.e_admin() or public.ha_funzione('resp_legale')) then
        raise exception 'Riassegna il responsabile legale' using errcode = '42501';
    end if;
    if coalesce(length(btrim(il_motivo)), 0) < 5 then
        raise exception 'Scrivi perché la pratica cambia avvocato' using errcode = '22023';
    end if;
    avv_id := public.avvocato_scelto(l_avvocato);
    select coalesce(public.id_con_account(p), p.id::text) into avv from public.persone p where p.id = avv_id;
    select * into m from public.pratiche_morosita where id = la_morosita for update;
    if not found or m.chiusa_il is not null or m.stato <> 'passata_al_legale' then
        raise exception 'Pratica non trovata, chiusa o non al legale' using errcode = 'P0002';
    end if;
    d := coalesce(m.dati, '{}'::jsonb);
    arr := coalesce(d -> 'passaggiLegale', '[]'::jsonb);
    ultima := arr -> (jsonb_array_length(arr) - 1);
    if ultima ->> 'avvocatoId' = avv then
        raise exception 'La pratica è già affidata a questo avvocato' using errcode = '22023';
    end if;
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    arr := arr || jsonb_build_array(coalesce(ultima, '{}'::jsonb) || jsonb_build_object(
        'decisione', 'passata', 'decisoDa', io, 'decisoIl', to_char(current_date, 'YYYY-MM-DD'),
        'avvocatoId', avv, 'avvocatoPrecedente', ultima ->> 'avvocatoId',
        'riassegnata', true, 'motivoRiassegnazione', btrim(il_motivo), 'notaDecisione', btrim(il_motivo)));
    update public.pratiche_morosita set dati = d || jsonb_build_object('passaggiLegale', arr) where id = la_morosita;
end $$;
revoke all on function public.riassegna_pratica_avvocato(uuid, text, text) from public, anon;
grant execute on function public.riassegna_pratica_avvocato(uuid, text, text) to authenticated;

-- ─── Ritirare dall'avvocato (torna al gestore) ───────────────────────────────
create or replace function public.ritira_pratica_avvocato(la_morosita uuid, il_motivo text)
returns void language plpgsql security definer set search_path = '' as $$
declare m public.pratiche_morosita; d jsonb; arr jsonb; ultima jsonb; io text; torna text;
begin
    if not (public.e_admin() or public.ha_funzione('resp_legale')) then
        raise exception 'Ritira il responsabile legale' using errcode = '42501';
    end if;
    if coalesce(length(btrim(il_motivo)), 0) < 5 then
        raise exception 'Scrivi perché la pratica torna al gestore' using errcode = '22023';
    end if;
    select * into m from public.pratiche_morosita where id = la_morosita for update;
    if not found or m.chiusa_il is not null or m.stato <> 'passata_al_legale' then
        raise exception 'Pratica non trovata, chiusa o non al legale' using errcode = 'P0002';
    end if;
    d := coalesce(m.dati, '{}'::jsonb);
    arr := coalesce(d -> 'passaggiLegale', '[]'::jsonb);
    ultima := arr -> (jsonb_array_length(arr) - 1);
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    -- Lo stato di prima, se il passaggio lo aveva scritto; altrimenti si ricava dalla pratica.
    torna := coalesce(nullif(ultima ->> 'statoPrima', 'passata_al_legale'), public.stato_senza_legale(la_morosita));
    if torna not in ('aperta', 'in_contatto', 'piano_proposto', 'piano_attivo') then
        torna := public.stato_senza_legale(la_morosita);
    end if;
    arr := arr || jsonb_build_array(jsonb_build_object(
        'motivo', ultima ->> 'motivo', 'richiestoDa', ultima ->> 'richiestoDa', 'richiestoIl', ultima ->> 'richiestoIl',
        'decisione', 'ritirata', 'decisoDa', io, 'decisoIl', to_char(current_date, 'YYYY-MM-DD'),
        'avvocatoId', null, 'avvocatoPrecedente', ultima ->> 'avvocatoId',
        'motivoRitiro', btrim(il_motivo), 'notaDecisione', btrim(il_motivo)));
    update public.pratiche_morosita
       set dati = d || jsonb_build_object('passaggiLegale', arr), stato = torna
     where id = la_morosita;
end $$;
revoke all on function public.ritira_pratica_avvocato(uuid, text) from public, anon;
grant execute on function public.ritira_pratica_avvocato(uuid, text) to authenticated;

-- ─── Supervisione dell'avvocato ──────────────────────────────────────────────
-- La chiede il credit manager (o il responsabile legale, o l'admin). L'avvocato
-- lo sceglie il responsabile legale (o l'admin): subito, se la chiede lui, oppure
-- dopo con assegna_supervisione_avvocato. Senza scelta resta «da assegnare».
drop function if exists public.chiedi_supervisione_avvocato(uuid, text);
create or replace function public.chiedi_supervisione_avvocato(la_morosita uuid, la_nota text default null, l_avvocato text default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare avv uuid; v uuid;
begin
    if not (public.e_admin() or public.ha_funzione('gestore_pratica') or public.ha_funzione('resp_legale')) then
        raise exception 'Lo chiede il credit manager' using errcode = '42501';
    end if;
    if nullif(btrim(coalesce(l_avvocato, '')), '') is not null then
        if not (public.e_admin() or public.ha_funzione('resp_legale')) then
            raise exception 'L''avvocato lo sceglie il responsabile legale' using errcode = '42501';
        end if;
        avv := public.avvocato_scelto(l_avvocato);
    end if;
    if not exists (select 1 from public.pratiche_morosita where id = la_morosita and chiusa_il is null) then
        raise exception 'Pratica non trovata o chiusa' using errcode = 'P0002';
    end if;
    if exists (select 1 from public.supervisioni_avvocato where morosita_id = la_morosita and parere_il is null) then
        raise exception 'Supervisione già richiesta' using errcode = '23505';
    end if;
    insert into public.supervisioni_avvocato (morosita_id, richiesta_da, avvocato_id, nota)
    values (la_morosita, public.mia_persona(), avv, nullif(trim(la_nota), '')) returning id into v;
    return v;
end;
$$;
revoke all on function public.chiedi_supervisione_avvocato(uuid, text, text) from public, anon;
grant execute on function public.chiedi_supervisione_avvocato(uuid, text, text) to authenticated;

create or replace function public.assegna_supervisione_avvocato(la_supervisione uuid, l_avvocato text)
returns void language plpgsql security definer set search_path = ''
as $$
declare avv uuid;
begin
    if not (public.e_admin() or public.ha_funzione('resp_legale')) then
        raise exception 'L''avvocato lo sceglie il responsabile legale' using errcode = '42501';
    end if;
    avv := public.avvocato_scelto(l_avvocato);
    update public.supervisioni_avvocato set avvocato_id = avv
     where id = la_supervisione and parere_il is null;
    if not found then raise exception 'Supervisione non trovata o già con il parere' using errcode = 'P0002'; end if;
end;
$$;
revoke all on function public.assegna_supervisione_avvocato(uuid, text) from public, anon;
grant execute on function public.assegna_supervisione_avvocato(uuid, text) to authenticated;

-- L'elenco: l'avvocato vede le sue; chi l'ha chiesta le sue; il responsabile
-- legale e l'admin tutte (per assegnarle). In più: chi è l'avvocato.
create or replace function public.avvocato_supervisioni()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id::text, 'pratica', m.codice, 'importo', m.importo, 'mesi', m.mesi_scoperti,
        'stato', m.stato, 'nota', s.nota, 'richiesta', s.richiesta_il, 'parere', s.parere, 'parereIl', s.parere_il,
        'richiestaDa', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = s.richiesta_da),
        'avvocatoId', (select coalesce(public.id_con_account(p), p.id::text) from public.persone p where p.id = s.avvocato_id),
        'avvocato', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = s.avvocato_id)
    ) order by s.richiesta_il desc), '[]'::jsonb)
    from public.supervisioni_avvocato s join public.pratiche_morosita m on m.id = s.morosita_id
    where s.avvocato_id = public.mia_persona() or s.richiesta_da = public.mia_persona()
       or public.e_admin() or public.ha_funzione('resp_legale'));
end;
$$;
revoke all on function public.avvocato_supervisioni() from public, anon;
grant execute on function public.avvocato_supervisioni() to authenticated;

-- ─── Affidamento: dall'ultimo passaggio al legale, mai dal colore ────────────
-- Stessa regola del file 74 (l'avvocatoId dell'ultimo passaggio): «respinta» e
-- «ritirata» lo lasciano vuoto, la riassegnazione lo cambia.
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

-- La Panoramica conta le pratiche affidate (aperte e chiuse) con la stessa regola.
create or replace function public.avvocato_riepilogo()
returns jsonb language sql stable security definer set search_path = ''
as $$
    with mie as (select m.* from public.pratiche_morosita m where public.avvocato_della_pratica(m.id))
    select jsonb_build_object(
        'sfrattiAperti', (select count(*) from mie where chiusa_il is null),
        'sfrattiChiusi', (select count(*) from mie where chiusa_il is not null),
        'compensiMaturati', (select coalesce(sum(importo), 0) from public.compensi_avvocato where avvocato_id = public.mia_persona() and stato <> 'pagato'),
        'compensiPagati', (select coalesce(sum(importo), 0) from public.compensi_avvocato where avvocato_id = public.mia_persona() and stato = 'pagato'),
        'supervisioniAperte', (select count(*) from public.supervisioni_avvocato where avvocato_id = public.mia_persona() and parere_il is null));
$$;
revoke all on function public.avvocato_riepilogo() from public, anon;
grant execute on function public.avvocato_riepilogo() to authenticated;

-- ─── Contatti delle parti per l'avvocato affidatario ─────────────────────────
-- Gli interni come prima (nome, email, telefono). L'avvocato a cui è affidata
-- una pratica di quel contratto: tutti i dati delle parti. Tutti gli altri: il nome.
create or replace function public.parte_del_contratto(il_contratto uuid, il_verso public.verso_posizione)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with chi as (
        select public.e_interno() as interno,
               exists (select 1 from public.pratiche_morosita m
                        where m.contratto_id = il_contratto and public.avvocato_della_pratica(m.id)) as avvocato
    )
    select jsonb_build_object(
        'personaId', public.id_con_account(pe),
        'soggettoId', pe.codice_demo,
        'nome', public.nome_persona(pe),
        'email', case when chi.interno or chi.avvocato then pe.email end,
        'telefono', case when chi.interno or chi.avvocato then pe.telefono end
    ) || case when chi.avvocato then jsonb_build_object(
        'tipo', pe.tipo,
        'ragioneSociale', pe.ragione_sociale,
        'partitaIva', pe.partita_iva,
        'codiceFiscale', pe.codice_fiscale,
        'dataNascita', pe.data_nascita,
        'luogoNascita', pe.luogo_nascita,
        'indirizzo', pe.indirizzo,
        'pec', pe.fatturazione ->> 'pec',
        'residenza', nullif(concat_ws(', ', pe.fatturazione ->> 'indirizzo', nullif(concat_ws(' ', pe.fatturazione ->> 'cap', pe.fatturazione ->> 'citta'), ''),
                                      pe.fatturazione ->> 'provincia'), '')
    ) else '{}'::jsonb end
    from public.posizioni p join public.persone pe on pe.id = p.persona_id, chi
    where p.contratto_id = il_contratto and p.verso = il_verso and p.al is null
    order by p.dal desc
    limit 1;
$$;
-- Come deciso nel file 82: funzione di appoggio, non si chiama da sola (la usa contratti_visibili).
revoke all on function public.parte_del_contratto(uuid, public.verso_posizione) from public, anon, authenticated;
