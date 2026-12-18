-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║  CRIA — 83_decisioni.sql                                                 ║
-- ║  Le decisioni del titolare dopo il collaudo 3, in un solo file.          ║
-- ║                                                                          ║
-- ║  1  Cancellazione dei documenti scaduti (solo dove la legge la impone)   ║
-- ║  2  Chi vede i documenti: avvocato solo le sue pratiche; marketing,      ║
-- ║     IT e DPO nessun documento                                            ║
-- ║  3  P2: vietato «bonifico alla scadenza» + «indennizzo subito»           ║
-- ║  4  Certificato: verifica pubblica dal database, emissione e revoca      ║
-- ║  5  Piano di rientro: codice OTP, un solo piano attivo per pratica       ║
-- ║  8  Prezzi e codici del listino                                          ║
-- ║  (6 giorni per contestare = 5: nel database c'era già, cambia il pannello;║
-- ║   7: nessuna modifica)                                                   ║
-- ║                                                                          ║
-- ║  Fase E (decisioni del titolare):                                        ║
-- ║  E2 candidato rifiutato → i suoi documenti si cancellano a +30 giorni    ║
-- ║  E3 lavori programmati (cron) con gli orari notturni confermati          ║
-- ║  E4 P1E tolto dal listino                                                ║
-- ║                                                                          ║
-- ║  Si può rieseguire quante volte si vuole. Va dopo 82_collaudo.sql.       ║
-- ╚══════════════════════════════════════════════════════════════════════════╝


-- ═════════════════════════════════════════════════════════════════════════════
-- 1. DOCUMENTI: CANCELLAZIONE
--    I documenti restano finché il contratto è attivo; a fine contratto si
--    archiviano secondo la legge; si cancellano a 30 giorni SOLO dove la legge
--    lo impone (es. candidati non assunti, §14.5). Quindi non c'è nessuna
--    cancellazione generale: si cancella solo la riga con `cancellare_il`
--    scritto e scaduto. Nessun file dello schema scrive `cancellare_il`: chi
--    deve cancellare per legge lo deve impostare (vedi D.md).
-- ═════════════════════════════════════════════════════════════════════════════
create or replace function public.cancella_documenti_scaduti()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    quanti integer := 0;
    d public.documenti;
    oggi date := (now() at time zone 'Europe/Rome')::date;
begin
    perform pg_advisory_xact_lock(hashtext('cria:cancella_documenti_scaduti'));
    for d in select * from public.documenti
              where cancellato_il is null and cancellare_il is not null and cancellare_il <= oggi
              order by cancellare_il, id
    loop
        if d.percorso is not null then
            delete from storage.objects where bucket_id = 'documenti' and name = d.percorso;
        end if;
        -- La riga resta, senza percorso: così si sa che il documento c'era ed è stato cancellato.
        update public.documenti set cancellato_il = now(), percorso = null,
               motivo = coalesce(motivo, 'Conservazione scaduta')
         where id = d.id;
        insert into public.audit_log (attore_id, attore_email, azione, entita_tipo, entita_id, campo, prima, dopo, motivo)
        values (null, 'sistema', 'documento_cancellato_per_scadenza', 'documento', d.id, 'cancellare_il',
                to_jsonb(d.cancellare_il), null, 'Conservazione scaduta: ' || d.tipo);
        quanti := quanti + 1;
    end loop;
    return quanti;
end;
$$;
revoke all on function public.cancella_documenti_scaduti() from public, anon, authenticated;
grant execute on function public.cancella_documenti_scaduti() to service_role;

-- ─── E2. Candidato rifiutato: i suoi documenti partono per la cancellazione ──
-- Decisione del titolare (fase E, punto 2): quando un candidato viene rifiutato,
-- `cancellare_il` dei suoi documenti parte da solo a +30 giorni (§14.5). Vale per
-- i documenti di QUEL procedimento, non per gli altri. Il rifiuto che esiste nello
-- schema è la pratica che diventa «respinta» (delibera_pratica, 52, o avanza_pratica):
-- il trigger scatta qualunque sia la funzione che respinge.
--   • Flusso AB: i documenti della pratica che NON sono del proprietario (il titolare
--     della pratica) sono quelli del candidato.
--   • Flusso D (autocandidatura P7 come pratica): il candidato è il titolare, quindi
--     tutti i documenti della pratica sono i suoi.
-- Non si tocca un documento già cancellato o con una data già scritta.
create or replace function public.conservazione_al_rifiuto_pratica()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    if new.stato = 'respinta' and old.stato is distinct from new.stato then
        update public.documenti d
           set cancellare_il = (now() at time zone 'Europe/Rome')::date + 30
         where d.entita_tipo = 'pratica' and d.entita_id = new.id
           and d.cancellato_il is null and d.cancellare_il is null
           and (new.tipo_flusso = 'D' or d.persona_id is distinct from new.persona_id);
    end if;
    return new;
end;
$$;
drop trigger if exists pratiche_conservazione_rifiuto_trg on public.pratiche;
create trigger pratiche_conservazione_rifiuto_trg after update on public.pratiche
    for each row execute function public.conservazione_al_rifiuto_pratica();

-- La stessa regola sull'autocandidatura (tabella autocandidature, stato «respinta»).
-- Oggi NESSUNA funzione dello schema respinge un'autocandidatura (lo stato esiste
-- nell'elenco ma nessuno lo scrive): il trigger è pronto per quando ci sarà, e i
-- documenti sono quelli attaccati all'autocandidatura o portati come prove.
create or replace function public.conservazione_al_rifiuto_autocandidatura()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    if new.stato = 'respinta' and old.stato is distinct from new.stato then
        update public.documenti d
           set cancellare_il = (now() at time zone 'Europe/Rome')::date + 30
         where d.cancellato_il is null and d.cancellare_il is null
           and ((d.entita_tipo = 'autocandidatura' and d.entita_id = new.id)
             or d.id in (select pa.documento_id from public.prove_autocandidatura pa
                          where pa.autocandidatura_id = new.id and pa.documento_id is not null));
    end if;
    return new;
end;
$$;
drop trigger if exists autocandidature_conservazione_rifiuto_trg on public.autocandidature;
create trigger autocandidature_conservazione_rifiuto_trg after update on public.autocandidature
    for each row execute function public.conservazione_al_rifiuto_autocandidatura();


-- ═════════════════════════════════════════════════════════════════════════════
-- 2. DOCUMENTI: CHI LI VEDE
--    Avvocato: solo i documenti delle pratiche assegnate a lui.
--    Marketing, IT e DPO: nessun documento (né dalle funzioni, né dalle
--    tabelle, né dal magazzino file). Gli altri ruoli interni restano come prima.
-- ═════════════════════════════════════════════════════════════════════════════

-- Chi, dentro CRIA, può vedere i documenti: l'admin e gli interni tranne marketing, IT e DPO.
create or replace function public.puo_vedere_documenti()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select public.e_admin() or exists (
        select 1 from public.ruoli r
         where r.persona_id = public.mia_persona()
           and r.ruolo in ('admin', 'interno')
           and coalesce(r.funzione, '') not in ('marketing', 'it', 'dpo')
    );
$$;
revoke all on function public.puo_vedere_documenti() from public, anon;
grant execute on function public.puo_vedere_documenti() to authenticated;

-- Un documento sta in una pratica assegnata all'avvocato che guarda?
-- «Assegnata» = pratica con lui come avvocato, oppure morosità affidata a lui (ultimo passaggio al legale).
-- Del documento contano la pratica, la morosità, il contratto di quelle pratiche e le persone di quel contratto.
create or replace function public.avvocato_vede_documento(l_entita text, l_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select public.e_avvocato() and case l_entita
        when 'pratica' then exists (
            select 1 from public.pratiche p where p.id = l_id and p.avvocato_id = public.mia_persona())
        when 'morosita' then public.avvocato_della_pratica(l_id)
        when 'contratto' then
            exists (select 1 from public.pratiche p where p.contratto_id = l_id and p.avvocato_id = public.mia_persona())
            or exists (select 1 from public.pratiche_morosita m where m.contratto_id = l_id and public.avvocato_della_pratica(m.id))
        when 'persona' then
            exists (select 1 from public.pratiche p where p.persona_id = l_id and p.avvocato_id = public.mia_persona())
            or exists (select 1 from public.pratiche p join public.posizioni po on po.contratto_id = p.contratto_id
                        where po.persona_id = l_id and p.avvocato_id = public.mia_persona())
            or exists (select 1 from public.pratiche_morosita m join public.posizioni po on po.contratto_id = m.contratto_id
                        where po.persona_id = l_id and public.avvocato_della_pratica(m.id))
        else false
    end;
$$;
revoke all on function public.avvocato_vede_documento(text, uuid) from public, anon;
grant execute on function public.avvocato_vede_documento(text, uuid) to authenticated;

-- Il file (percorso nel magazzino) può essere letto da questo avvocato?
-- Documenti delle sue pratiche, accordi delle sue morosità, documenti legali per lui (o per ogni avvocato).
create or replace function public.avvocato_puo_leggere_file(il_nome text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select public.e_avvocato() and (
        exists (select 1 from public.documenti_legali dl
                 where dl.percorso = il_nome and (dl.avvocato_id is null or dl.avvocato_id = public.mia_persona()))
        or exists (select 1 from public.documenti d
                    where d.percorso = il_nome and d.cancellato_il is null
                      and public.avvocato_vede_documento(d.entita_tipo, d.entita_id))
        or exists (select 1 from public.accordi_pratica a
                    where a.percorso = il_nome and public.avvocato_della_pratica(a.morosita_id))
    );
$$;
revoke all on function public.avvocato_puo_leggere_file(text) from public, anon;
grant execute on function public.avvocato_puo_leggere_file(text) to authenticated;

-- Chi può attaccare un documento a cosa: gli interni solo se possono vedere i documenti.
create or replace function public.posso_sul_documento(l_entita text, l_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select case
        when public.e_interno() and public.puo_vedere_documenti() then true
        when l_entita = 'persona' then l_id = public.mia_persona()
        when l_entita = 'contratto' then exists (
            select 1 from public.posizioni p
            where p.contratto_id = l_id and p.persona_id = public.mia_persona()
        )
        when l_entita = 'immobile' then exists (
            select 1 from public.titolarita t
            where t.immobile_id = l_id and t.persona_id = public.mia_persona() and t.al is null
        )
        else false
    end;
$$;

create or replace function public.documenti_visibili()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object(
        'id', d.id,
        'personaId', public.id_con_account(pe),
        'soggettoId', pe.codice_demo,
        'entitaTipo', d.entita_tipo,
        'entitaId', d.entita_id,
        'contrattoId', case when d.entita_tipo = 'contratto' then (select coalesce(k.codice_demo, k.id::text) from public.contratti k where k.id = d.entita_id) end,
        'tipo', d.tipo,
        'nome', d.nome_file,
        'percorso', d.percorso,
        'mime', d.mime,
        'dimensione', d.dimensione,
        'stato', d.stato,
        'motivo', d.motivo,
        'caricatoIl', d.caricato_il::date,
        'verificatoIl', d.verificato_il::date,
        'verificatoDa', (select public.nome_persona(v) from public.persone v where v.id = d.verificato_da),
        'cancellatoIl', d.cancellato_il::date,
        'conservazioneFinoA', d.cancellare_il
    ) order by d.caricato_il desc), '[]'::jsonb)
    from public.documenti d
    left join public.persone pe on pe.id = d.persona_id
    where d.cancellato_il is null
      and ((public.e_interno() and public.puo_vedere_documenti())
           or d.persona_id = public.mia_persona()
           or public.posso_sul_documento(d.entita_tipo, d.entita_id)
           or public.avvocato_vede_documento(d.entita_tipo, d.entita_id));
$$;

-- Gli accordi caricati sulla pratica sono documenti: li legge chi vede i documenti e l'avvocato della pratica.
create or replace function public.accordi_pratica_elenco(la_morosita uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
    if not ((public.e_interno() and public.puo_vedere_documenti()) or public.avvocato_della_pratica(la_morosita)) then
        raise exception 'Non autorizzato' using errcode = '42501';
    end if;
    return (select coalesce(jsonb_agg(jsonb_build_object(
        'id', a.id::text, 'il', a.caricato_il, 'descrizione', a.descrizione, 'percorso', a.percorso, 'nomeFile', a.nome_file,
        'chi', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = a.caricato_da)
    ) order by a.caricato_il desc), '[]'::jsonb)
      from public.accordi_pratica a where a.morosita_id = la_morosita);
end;
$$;

-- Le pratiche e le autocandidature riportano anche l'elenco dei documenti (nomi e stati): chi non può
-- vedere i documenti riceve la pratica senza quell'elenco.
create or replace function public.dati_senza_documenti(i_dati jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
    select case
        when i_dati is null then null
        when jsonb_typeof(i_dati -> 'candidato') = 'object'
            then jsonb_set(i_dati - 'documentiProprietario', '{candidato}', (i_dati -> 'candidato') - 'documenti')
        else i_dati - 'documentiProprietario'
    end;
$$;
revoke all on function public.dati_senza_documenti(jsonb) from public, anon;
grant execute on function public.dati_senza_documenti(jsonb) to authenticated;

create or replace function public.pratiche_visibili()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce(jsonb_agg(
        coalesce(case when public.e_interno() and not public.puo_vedere_documenti()
                      then public.dati_senza_documenti(p.dati) else p.dati end, '{}'::jsonb) || jsonb_build_object(
            'id', coalesce(p.codice, p.id::text),
            'praticaDb', p.id,
            'personaId', public.id_con_account(pe),
            'soggettoId', pe.codice_demo,
            'prodotto', p.prodotto,
            'stato', public.stato_pratica_breve(p.stato),
            'canone', p.canone,
            'apertaIl', p.aperta_il::date,
            'quotaPagataIl', p.quota_pagata_il,
            'contrattoId', (select coalesce(k.codice_demo, k.id::text) from public.contratti k where k.id = p.contratto_id),
            'dalDatabase', true
        ) order by p.aperta_il desc), '[]'::jsonb)
    from public.pratiche p
    left join public.persone pe on pe.id = p.persona_id
    where public.e_interno()
       or p.persona_id = public.mia_persona()
       or p.commerciale_id = public.mia_persona()
       or p.avvocato_id = public.mia_persona();
$$;

create or replace function public.autocandidature_visibili()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce(jsonb_agg(
        coalesce(case when public.e_interno() and not public.puo_vedere_documenti()
                      then a.dati - 'prove' else a.dati end, '{}'::jsonb) || jsonb_build_object(
            'id', coalesce(a.codice, a.id::text),
            'autocandidaturaDb', a.id,
            'personaId', public.id_con_account(pe),
            'apertaIl', a.aperta_il::date,
            'stato', a.stato,
            'referenze', public.referenze_dell_autocandidatura(a.id)
        ) order by a.aperta_il desc), '[]'::jsonb)
    from public.autocandidature a
    left join public.persone pe on pe.id = a.persona_id
    where public.e_interno() or a.persona_id = public.mia_persona();
$$;

-- La regola scritta nella tabella delle visibilità: DPO, IT e marketing nessun documento.
do $$
declare r record;
begin
    for r in
        update public.visibilita_regole
           set livello = 'nessuno', attiva_dal = now()
         where dato = 'documenti' and funzione in ('dpo', 'it', 'marketing') and livello <> 'nessuno'
        returning funzione
    loop
        insert into public.audit_log (attore_email, azione, entita_tipo, campo, dopo, motivo)
        values ('sistema', 'visibilita_decisione_titolare', 'visibilita_regola', 'documenti/' || r.funzione,
                to_jsonb('nessuno'::text), 'Decisione del titolare: marketing, IT e DPO non vedono documenti');
    end loop;
end $$;

-- Tabella dei documenti: anche se una regola venisse riaperta, marketing, IT e DPO non leggono.
drop policy if exists documenti_interni on public.documenti;
create policy documenti_interni on public.documenti for select to authenticated
    using ((select public.puo_vedere_documenti()) and (select public.puo_vedere('documenti', entita_tipo, entita_id)));

-- Magazzino file «documenti»: gli interni (esclusi marketing, IT, DPO) come prima; la cartella legali/ all'ufficio legale;
-- l'avvocato solo i file delle sue pratiche (e i documenti legali per lui).
drop policy if exists documenti_leggi on storage.objects;
create policy documenti_leggi on storage.objects for select to authenticated
    using (bucket_id = 'documenti' and (
        (storage.foldername(name))[1] = (select public.mia_persona())::text
        or (coalesce((storage.foldername(name))[1], '') <> 'legali' and (select public.puo_vedere_documenti()))
        or (coalesce((storage.foldername(name))[1], '') = 'legali' and (select public.e_ufficio_legale()))
    ));
drop policy if exists documenti_carica on storage.objects;
create policy documenti_carica on storage.objects for insert to authenticated
    with check (bucket_id = 'documenti' and (
        (storage.foldername(name))[1] = (select public.mia_persona())::text
        or (coalesce((storage.foldername(name))[1], '') <> 'legali' and (select public.puo_vedere_documenti()))
        or (coalesce((storage.foldername(name))[1], '') = 'legali' and (select public.e_ufficio_legale()))
    ));
drop policy if exists documenti_togli on storage.objects;
create policy documenti_togli on storage.objects for delete to authenticated
    using (bucket_id = 'documenti' and (
        (coalesce((storage.foldername(name))[1], '') <> 'legali' and (select public.puo_vedere_documenti()))
        or (coalesce((storage.foldername(name))[1], '') = 'legali' and (select public.e_ufficio_legale()))
    ));
drop policy if exists documenti_leggi_legali on storage.objects;
drop policy if exists documenti_leggi_avvocato on storage.objects;
create policy documenti_leggi_avvocato on storage.objects for select to authenticated
    using (bucket_id = 'documenti' and (select public.avvocato_puo_leggere_file(name)));


-- ═════════════════════════════════════════════════════════════════════════════
-- 3. P2: NIENTE DOPPIO PAGAMENTO
--    «Bonifico al proprietario alla scadenza» + «indennizzo subito» sullo stesso
--    prodotto pagherebbe due volte lo stesso canone non incassato. Si vieta la
--    combinazione. I parametri stanno nel documento «prodotti» di documenti_sito
--    (modifiche → codice prodotto → bonificoProprietario / indennizzoAnticipato).
-- ═════════════════════════════════════════════════════════════════════════════
create or replace function public.prodotti_senza_doppio_pagamento(il_contenuto jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
    select not exists (
        select 1
          from jsonb_each(case when jsonb_typeof(il_contenuto -> 'modifiche') = 'object' then il_contenuto -> 'modifiche' else '{}'::jsonb end) t (k, v)
         where jsonb_typeof(t.v) = 'object'
           and t.v ->> 'bonificoProprietario' = 'alla_scadenza'
           and t.v ->> 'indennizzoAnticipato' = 'subito'
    );
$$;

-- Dati che violano già la regola: il bonifico passa a «dopo l'incasso» (con P2 incassa CRIA e l'indennizzo
-- copre il canone non pagato). Succede una volta sola: dopo la correzione la regola è vera e non si ripete.
do $$
declare r record;
begin
    for r in
        select d.chiave, t.k as codice
          from public.documenti_sito d,
               jsonb_each(case when jsonb_typeof(d.contenuto -> 'modifiche') = 'object' then d.contenuto -> 'modifiche' else '{}'::jsonb end) t (k, v)
         where d.chiave = 'prodotti' and jsonb_typeof(t.v) = 'object'
           and t.v ->> 'bonificoProprietario' = 'alla_scadenza' and t.v ->> 'indennizzoAnticipato' = 'subito'
    loop
        update public.documenti_sito
           set contenuto = jsonb_set(contenuto, array['modifiche', r.codice, 'bonificoProprietario'], '"dopo_incasso"'::jsonb),
               versione = versione + 1, aggiornato_il = now(), aggiornato_di = 'sistema'
         where chiave = r.chiave;
        insert into public.audit_log (attore_email, azione, entita_tipo, campo, prima, dopo, motivo)
        values ('sistema', 'prodotto_corretto_doppio_pagamento', 'documento_sito', 'prodotti/' || r.codice || '/bonificoProprietario',
                to_jsonb('alla_scadenza'::text), to_jsonb('dopo_incasso'::text),
                'Decisione del titolare: bonifico alla scadenza e indennizzo subito non si combinano');
    end loop;
end $$;

create or replace function public.vieta_doppio_pagamento_prodotto()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
    il_codice text;
begin
    if new.chiave <> 'prodotti' or public.prodotti_senza_doppio_pagamento(new.contenuto) then
        return new;
    end if;
    select t.k into il_codice
      from jsonb_each(new.contenuto -> 'modifiche') t (k, v)
     where jsonb_typeof(t.v) = 'object' and t.v ->> 'bonificoProprietario' = 'alla_scadenza' and t.v ->> 'indennizzoAnticipato' = 'subito'
     order by t.k limit 1;
    raise exception 'Per il prodotto % non si possono scegliere insieme «bonifico alla scadenza» e «indennizzo subito»: il proprietario riceverebbe due volte lo stesso canone. Scegline uno solo.', il_codice
        using errcode = '23514';
end;
$$;
drop trigger if exists documenti_sito_doppio_pagamento on public.documenti_sito;
create trigger documenti_sito_doppio_pagamento
    before insert or update on public.documenti_sito
    for each row execute function public.vieta_doppio_pagamento_prodotto();
revoke all on function public.vieta_doppio_pagamento_prodotto() from public, anon, authenticated;

alter table public.documenti_sito drop constraint if exists documenti_sito_doppio_pagamento;
alter table public.documenti_sito add constraint documenti_sito_doppio_pagamento
    check (chiave <> 'prodotti' or public.prodotti_senza_doppio_pagamento(contenuto));


-- ═════════════════════════════════════════════════════════════════════════════
-- 4. CERTIFICATO: VERIFICA PUBBLICA, EMISSIONE, REVOCA
-- ═════════════════════════════════════════════════════════════════════════════
insert into public.parametri (chiave, valore, descrizione)
values ('mesi_validita_certificato', 6, 'Mesi di validità di un certificato dall''emissione')
on conflict (chiave) do nothing;

alter table public.certificati add column if not exists documento_id uuid references public.documenti (id) on delete set null;
create sequence if not exists public.certificati_numero_seq;
revoke all on sequence public.certificati_numero_seq from anon, authenticated;
create index if not exists certificati_codice_normalizzato_idx
    on public.certificati (upper(replace(codice_pubblico, '-', '')));

-- Un certificato solo per autocandidatura (salvo quello revocato). Si crea se i dati lo permettono.
do $$
begin
    if not exists (select 1 from public.certificati where autocandidatura_id is not null and revocato_il is null
                    group by autocandidatura_id having count(*) > 1) then
        create unique index if not exists certificati_uno_per_autocandidatura
            on public.certificati (autocandidatura_id) where autocandidatura_id is not null and revocato_il is null;
    else
        raise notice 'Ci sono autocandidature con più certificati validi: l''indice certificati_uno_per_autocandidatura non è stato creato.';
    end if;
end $$;

-- I tentativi di verifica da fuori: si tiene un'impronta dell'indirizzo, non l'indirizzo.
create table if not exists public.verifiche_certificato_tentativi (
    id      bigint generated always as identity primary key,
    chiave  text not null,
    il      timestamptz not null default now()
);
create index if not exists verifiche_certificato_tentativi_idx on public.verifiche_certificato_tentativi (chiave, il desc);
alter table public.verifiche_certificato_tentativi enable row level security;
revoke all on public.verifiche_certificato_tentativi from anon, authenticated;

-- Controllo pubblico (senza account). Restituisce solo: esito, codice, nome e cognome, data di emissione e validità.
-- Esiti: autentico | scaduto | revocato | non_trovato | troppi_tentativi.
-- Il codice ha 8 caratteri su 34 (circa 1,8 mila miliardi di combinazioni): con il limite di tentativi per indirizzo
-- non si può indovinare. Un certificato revocato non mostra nulla della persona.
create or replace function public.certificato_dal_codice(il_codice text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
    pulito text := upper(regexp_replace(coalesce(il_codice, ''), '[^A-Za-z0-9]', '', 'g'));
    intestazioni jsonb;
    ip text;
    impronta text;
    recenti integer;
    c public.certificati;
    p public.persone;
    scade date;
    oggi date := (now() at time zone 'Europe/Rome')::date;
    limite constant integer := 20;
begin
    begin
        intestazioni := nullif(current_setting('request.headers', true), '')::jsonb;
    exception when others then
        intestazioni := null;
    end;
    ip := coalesce(nullif(intestazioni ->> 'cf-connecting-ip', ''), nullif(intestazioni ->> 'x-real-ip', ''),
                   nullif(trim(both ' ' from (string_to_array(coalesce(intestazioni ->> 'x-forwarded-for', ''), ','))[
                       array_length(string_to_array(coalesce(intestazioni ->> 'x-forwarded-for', ''), ','), 1)]), ''),
                   'sconosciuto');
    impronta := encode(extensions.digest(convert_to('cria-verifica-certificato:' || ip, 'UTF8'), 'sha256'), 'hex');

    if random() < 0.02 then
        delete from public.verifiche_certificato_tentativi where il < now() - interval '1 day';
    end if;
    select count(*) into recenti from public.verifiche_certificato_tentativi t
     where t.chiave = impronta and t.il > now() - interval '10 minutes';
    if recenti >= limite then
        return jsonb_build_object('esito', 'troppi_tentativi', 'riprovaTraMinuti', 10);
    end if;
    insert into public.verifiche_certificato_tentativi (chiave) values (impronta);

    if length(pulito) = 8 then pulito := 'CRIA' || pulito; end if;
    if pulito !~ '^CRIA[A-Z2-9]{8}$' then
        return jsonb_build_object('esito', 'non_trovato');
    end if;

    select * into c from public.certificati
     where upper(replace(codice_pubblico, '-', '')) = pulito
     limit 1;
    if not found then
        return jsonb_build_object('esito', 'non_trovato');
    end if;
    if c.revocato_il is not null then
        return jsonb_build_object('esito', 'revocato', 'codice', c.codice_pubblico, 'revocatoIl', c.revocato_il::date);
    end if;

    select * into p from public.persone where id = c.persona_id;
    scade := coalesce(c.scade_il, (c.emesso_il::date + (coalesce(public.parametro('mesi_validita_certificato'), 6)::integer || ' months')::interval)::date);

    -- Ogni verifica riuscita si vede nell'area dell'inquilino (quando, non chi). Si tengono le ultime 200.
    update public.certificati
       set dati = jsonb_set(coalesce(dati, '{}'::jsonb), '{verifiche}',
                   coalesce((select jsonb_agg(u.x order by u.n) from (
                       select t.x, t.n from jsonb_array_elements(coalesce(dati -> 'verifiche', '[]'::jsonb) ||
                              to_jsonb(to_char(now() at time zone 'Europe/Rome', 'YYYY-MM-DD HH24:MI'))) with ordinality t (x, n)
                       order by t.n desc limit 200) u), '[]'::jsonb))
     where id = c.id;

    return jsonb_build_object(
        'esito', case when scade < oggi then 'scaduto' else 'autentico' end,
        'codice', c.codice_pubblico,
        'nome', coalesce(p.nome, p.ragione_sociale),
        'cognome', p.cognome,
        'emessoIl', c.emesso_il::date,
        'validoFinoAl', scade
    );
end;
$$;
revoke all on function public.certificato_dal_codice(text) from public;
grant execute on function public.certificato_dal_codice(text) to anon, authenticated;

-- Il codice pubblico: CRIA-XXXX-XXXX, lettere A-Z e cifre 2-9 (niente 0 e 1).
create or replace function public.nuovo_codice_certificato()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
    alfabeto constant text := 'ABCDEFGHIJKLMNOPQRSTUVWXYZ23456789';
    s text;
    i integer;
    byte integer;
begin
    loop
        s := '';
        for i in 1..8 loop
            byte := get_byte(extensions.gen_random_bytes(1), 0);
            -- 34 non divide 256: si scartano i valori che sbilancerebbero le lettere
            while byte >= 238 loop
                byte := get_byte(extensions.gen_random_bytes(1), 0);
            end loop;
            s := s || substr(alfabeto, (byte % 34) + 1, 1);
        end loop;
        s := 'CRIA-' || substr(s, 1, 4) || '-' || substr(s, 5, 4);
        exit when not exists (select 1 from public.certificati where codice_pubblico = s);
    end loop;
    return s;
end;
$$;
revoke all on function public.nuovo_codice_certificato() from public, anon, authenticated;

-- Emissione: dopo il pagamento confermato dell'autocandidatura. Scrive il certificato E il documento tra i
-- documenti salvati dell'inquilino. Non tocca Stripe: «pagamento confermato» = pagata_il scritta (e, se c'è
-- una vendita collegata, incassato > 0).
create or replace function public.emetti_certificato(
    l_autocandidatura uuid, il_semaforo public.semaforo,
    il_periodo_dal text default null, il_periodo_al text default null, i_mesi integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    a public.autocandidature;
    p public.persone;
    il_codice text;
    il_numero text;
    nuovo uuid;
    il_documento uuid;
    scade date;
    oggi date := (now() at time zone 'Europe/Rome')::date;
begin
    if not (public.e_admin() or public.ha_funzione('istruttoria') or public.ha_funzione('responsabile_operativo')) then
        raise exception 'Il certificato lo emette l''istruttoria' using errcode = '42501';
    end if;
    select * into a from public.autocandidature where id = l_autocandidatura for update;
    if not found then
        raise exception 'Autocandidatura non trovata' using errcode = 'P0002';
    end if;
    if a.stato in ('annullata', 'respinta') then
        raise exception 'Questa autocandidatura è chiusa senza certificato' using errcode = '22023';
    end if;
    if a.pagata_il is null
       or (a.vendita_id is not null and coalesce((select v.incassato from public.vendite v where v.id = a.vendita_id), 0) <= 0) then
        raise exception 'Il pagamento non risulta confermato: il certificato si emette dopo il pagamento' using errcode = '22023';
    end if;
    if il_periodo_dal is not null and il_periodo_dal !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
       or il_periodo_al is not null and il_periodo_al !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
        raise exception 'Il periodo si scrive come 2025-09' using errcode = '22023';
    end if;
    if exists (select 1 from public.certificati c where c.autocandidatura_id = a.id and c.revocato_il is null) then
        raise exception 'Per questa autocandidatura il certificato è già stato emesso' using errcode = '23505';
    end if;
    select * into p from public.persone where id = a.persona_id;

    il_codice := public.nuovo_codice_certificato();
    il_numero := 'CRT-' || to_char(oggi, 'YYYY') || '-' || lpad(nextval('public.certificati_numero_seq')::text, 5, '0');
    scade := (oggi + (coalesce(public.parametro('mesi_validita_certificato'), 6)::integer || ' months')::interval)::date;

    insert into public.certificati (numero, persona_id, ambito, semaforo, mesi_considerati, fonte, autocandidatura_id,
                                    emesso_il, scade_il, periodo_dal, periodo_al, codice_pubblico, dati)
    values (il_numero, a.persona_id, 'conduttore', il_semaforo, i_mesi, 'verificato_su_documentazione', a.id,
            now(), scade, il_periodo_dal, il_periodo_al, il_codice, jsonb_build_object('verifiche', '[]'::jsonb))
    returning id into nuovo;

    -- Il documento tra i documenti salvati dell'inquilino. Il file PDF lo collega chi lo genera (collega_pdf_certificato).
    insert into public.documenti (persona_id, entita_tipo, entita_id, tipo, nome_file, mime, stato,
                                  caricato_da, verificato_da, verificato_il, scadenza)
    values (a.persona_id, 'persona', a.persona_id, 'certificato', 'Certificato CRIA ' || il_numero || '.pdf', 'application/pdf', 'verificato',
            public.mia_persona(), public.mia_persona(), now(), scade)
    returning id into il_documento;
    update public.certificati set documento_id = il_documento where id = nuovo;

    update public.autocandidature
       set stato = 'certificata', conclusa_il = coalesce(conclusa_il, now())
     where id = a.id;

    insert into public.notifiche (destinatario_id, canale, tipo, titolo, testo, entita_tipo, entita_id)
    values (a.persona_id, 'in_app', 'certificato_emesso', 'Il tuo certificato è pronto',
            'Lo trovi tra i tuoi documenti. Chi riceve il certificato lo può verificare con il codice stampato accanto al QR.',
            'certificato', nuovo);
    insert into public.audit_log (attore_id, attore_email, azione, entita_tipo, entita_id, campo, dopo, motivo)
    values (public.mia_persona(), public.email_attore(), 'certificato_emesso', 'certificato', nuovo, 'numero', to_jsonb(il_numero), null);

    return jsonb_build_object('certificatoId', nuovo, 'numero', il_numero, 'codice', il_codice,
                              'emessoIl', oggi, 'validoFinoAl', scade, 'documentoId', il_documento);
end;
$$;

-- Il PDF del certificato: chi lo genera scrive il percorso (nella cartella dell'inquilino), e il documento lo trova.
create or replace function public.collega_pdf_certificato(il_certificato uuid, il_percorso text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    c public.certificati;
begin
    if not (auth.uid() is null or public.e_admin() or public.ha_funzione('istruttoria') or public.ha_funzione('responsabile_operativo')) then
        raise exception 'Il file del certificato lo collega l''istruttoria' using errcode = '42501';
    end if;
    select * into c from public.certificati where id = il_certificato for update;
    if not found then
        raise exception 'Certificato non trovato' using errcode = 'P0002';
    end if;
    if il_percorso is null or il_percorso not like c.persona_id::text || '/%' then
        raise exception 'Il file deve stare nella cartella dell''inquilino' using errcode = '22023';
    end if;
    update public.certificati set percorso_pdf = il_percorso where id = c.id;
    update public.documenti set percorso = il_percorso where id = c.documento_id;
end;
$$;

-- Revoca: la fa un ruolo interno autorizzato (admin, istruttoria, responsabile operativo). Non si annulla.
create or replace function public.revoca_certificato(il_certificato uuid, il_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    c public.certificati;
begin
    if not (public.e_admin() or public.ha_funzione('istruttoria') or public.ha_funzione('responsabile_operativo')) then
        raise exception 'Il certificato lo revoca l''istruttoria' using errcode = '42501';
    end if;
    if coalesce(length(btrim(il_motivo)), 0) < 5 then
        raise exception 'Serve il motivo della revoca' using errcode = '22023';
    end if;
    select * into c from public.certificati where id = il_certificato for update;
    if not found then
        raise exception 'Certificato non trovato' using errcode = 'P0002';
    end if;
    if c.revocato_il is not null then
        raise exception 'Il certificato è già revocato' using errcode = '22023';
    end if;
    update public.certificati set revocato_il = now(), motivo_revoca = btrim(il_motivo) where id = c.id;
    update public.documenti set motivo = 'Certificato revocato: ' || btrim(il_motivo) where id = c.documento_id;
    insert into public.audit_log (attore_id, attore_email, azione, entita_tipo, entita_id, campo, motivo)
    values (public.mia_persona(), public.email_attore(), 'certificato_revocato', 'certificato', c.id, 'revocato_il', btrim(il_motivo));
end;
$$;

revoke all on function public.emetti_certificato(uuid, public.semaforo, text, text, integer) from public, anon;
grant execute on function public.emetti_certificato(uuid, public.semaforo, text, text, integer) to authenticated;
revoke all on function public.collega_pdf_certificato(uuid, text) from public, anon;
grant execute on function public.collega_pdf_certificato(uuid, text) to authenticated, service_role;
revoke all on function public.revoca_certificato(uuid, text) from public, anon;
grant execute on function public.revoca_certificato(uuid, text) to authenticated;


-- ═════════════════════════════════════════════════════════════════════════════
-- 5. PIANO DI RIENTRO: ACCETTAZIONE CON CODICE (OTP), UN SOLO PIANO ATTIVO
-- ═════════════════════════════════════════════════════════════════════════════
alter table public.piani_rientro add column if not exists accettato_da uuid references public.persone (id) on delete set null;
alter table public.piani_rientro add column if not exists motivo_sostituzione text;
alter table public.piani_rientro drop constraint if exists piani_rientro_stato_check;
alter table public.piani_rientro add constraint piani_rientro_stato_check check (stato in (
    'proposto', 'approvato', 'respinto', 'attivo', 'saltato', 'completato', 'sostituito'));

-- Dati già presenti: se una pratica ha più di un piano «vivo», resta il più recente, gli altri passano a «sostituito».
update public.piani_rientro p
   set stato = 'sostituito', sostituito_il = coalesce(p.sostituito_il, current_date),
       motivo_sostituzione = coalesce(p.motivo_sostituzione, 'Sostituito dal piano più recente (sistemazione dei dati)'),
       aggiornato_il = now()
 where p.stato in ('proposto', 'approvato', 'attivo')
   and exists (select 1 from public.piani_rientro n
                where n.morosita_id = p.morosita_id and n.id <> p.id and n.stato in ('proposto', 'approvato', 'attivo')
                  and (n.proposto_il, n.id) > (p.proposto_il, p.id));

-- Un solo piano vivo per pratica.
create unique index if not exists piani_uno_solo_vivo on public.piani_rientro (morosita_id)
    where stato in ('proposto', 'approvato', 'attivo');

-- I codici di accettazione: salvati come impronta, 10 minuti, 5 tentativi, legati a persona e piano.
create table if not exists public.otp_piano (
    id              uuid primary key default gen_random_uuid(),
    persona_id      uuid not null references public.persone (id) on delete cascade,
    piano_id        uuid not null references public.piani_rientro (id) on delete cascade,
    codice_hash     text not null,
    canale          public.canale_notifica not null,
    creato_il       timestamptz not null default now(),
    scade_il        timestamptz not null,
    tentativi       integer not null default 0 check (tentativi >= 0),
    max_tentativi   integer not null default 5 check (max_tentativi > 0),
    usato_il        timestamptz,
    annullato_il    timestamptz
);
create unique index if not exists otp_piano_uno_valido on public.otp_piano (persona_id, piano_id)
    where usato_il is null and annullato_il is null;
create index if not exists otp_piano_piano_idx on public.otp_piano (piano_id, creato_il desc);
alter table public.otp_piano enable row level security;
revoke all on public.otp_piano from anon, authenticated;

-- La coda dei messaggi da inviare (email o SMS). L'invio vero è fuori da questo file: lo fa un servizio che
-- legge le righe «da_inviare» con la chiave di servizio. Non si legge dal pannello: dentro ci sono i codici.
create table if not exists public.coda_invii (
    id              uuid primary key default gen_random_uuid(),
    creato_il       timestamptz not null default now(),
    canale          public.canale_notifica not null check (canale in ('email', 'sms')),
    destinatario_id uuid references public.persone (id) on delete set null,
    destinazione    text not null,
    tipo            text not null,
    oggetto         text,
    testo           text not null,
    scade_il        timestamptz,
    stato           text not null default 'da_inviare' check (stato in ('da_inviare', 'inviato', 'errore')),
    tentativi       integer not null default 0,
    inviato_il      timestamptz,
    errore          text
);
create index if not exists coda_invii_da_inviare_idx on public.coda_invii (creato_il) where stato = 'da_inviare';
alter table public.coda_invii enable row level security;
revoke all on public.coda_invii from anon, authenticated;

-- Il piano è dell'inquilino che guarda? (conduttore del contratto della pratica)
create or replace function public.piano_e_mio(il_piano uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1 from public.piani_rientro pi
          join public.pratiche_morosita m on m.id = pi.morosita_id
          join public.posizioni po on po.contratto_id = m.contratto_id
         where pi.id = il_piano and po.persona_id = public.mia_persona() and po.verso = 'conduttore'
           and (po.al is null or po.al >= current_date)
    );
$$;
revoke all on function public.piano_e_mio(uuid) from public, anon;
grant execute on function public.piano_e_mio(uuid) to authenticated;

-- L'inquilino chiede il codice: arriva per email (o SMS, se manca l'email). Un nuovo codice annulla il precedente.
create or replace function public.richiedi_otp_piano(il_piano uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    io uuid := public.mia_persona();
    pi public.piani_rientro;
    m public.pratiche_morosita;
    pe public.persone;
    il_codice text;
    il_canale public.canale_notifica;
    la_destinazione text;
    la_scadenza timestamptz := now() + interval '10 minutes';
    mascherata text;
begin
    if io is null then
        raise exception 'Serve l''accesso' using errcode = '42501';
    end if;
    select * into pi from public.piani_rientro where id = il_piano for update;
    if not found then
        raise exception 'Piano non trovato' using errcode = 'P0002';
    end if;
    if not public.piano_e_mio(il_piano) then
        raise exception 'Questo piano non è tuo' using errcode = '42501';
    end if;
    if pi.respinto_il is not null or pi.sostituito_il is not null or pi.stato in ('respinto', 'sostituito', 'saltato', 'completato') then
        raise exception 'Questo piano non è più valido' using errcode = '22023';
    end if;
    if pi.accettato_il is not null then
        raise exception 'Il piano è già stato accettato' using errcode = '22023';
    end if;
    if pi.stato <> 'approvato' then
        raise exception 'Questo piano non è ancora pronto per essere accettato' using errcode = '22023';
    end if;
    select * into m from public.pratiche_morosita where id = pi.morosita_id;
    if m.chiusa_il is not null then
        raise exception 'La pratica è chiusa' using errcode = '22023';
    end if;
    if (select count(*) from public.otp_piano o where o.persona_id = io and o.piano_id = il_piano
         and o.creato_il > now() - interval '1 hour') >= 5 then
        raise exception 'Hai chiesto troppi codici: riprova tra un po''' using errcode = '54000';
    end if;
    select * into pe from public.persone where id = io;
    if nullif(btrim(pe.email), '') is not null then
        il_canale := 'email'; la_destinazione := btrim(pe.email);
        mascherata := left(la_destinazione, 1) || '***' || substr(la_destinazione, position('@' in la_destinazione));
    elsif nullif(btrim(pe.telefono), '') is not null then
        il_canale := 'sms'; la_destinazione := btrim(pe.telefono);
        mascherata := '***' || right(regexp_replace(la_destinazione, '[^0-9]', '', 'g'), 3);
    else
        raise exception 'Non abbiamo un indirizzo email o un numero a cui mandare il codice' using errcode = '22023';
    end if;

    -- 6 cifre da una fonte casuale sicura
    il_codice := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');

    update public.otp_piano set annullato_il = now()
     where persona_id = io and piano_id = il_piano and usato_il is null and annullato_il is null;
    insert into public.otp_piano (persona_id, piano_id, codice_hash, canale, scade_il)
    values (io, il_piano, extensions.crypt(il_codice, extensions.gen_salt('bf', 8)), il_canale, la_scadenza);
    insert into public.coda_invii (canale, destinatario_id, destinazione, tipo, oggetto, testo, scade_il)
    values (il_canale, io, la_destinazione, 'otp_piano',
            case when il_canale = 'email' then 'Il tuo codice CRIA per accettare il piano di rientro' end,
            'Il tuo codice CRIA è ' || il_codice || '. Vale 10 minuti. Se non l''hai chiesto tu, ignora questo messaggio e non dirlo a nessuno.',
            la_scadenza);
    return jsonb_build_object('ok', true, 'canale', il_canale, 'destinazione', mascherata,
                              'scadeIl', la_scadenza, 'minutiValidita', 10, 'tentativiMax', 5);
end;
$$;

-- L'inquilino accetta il piano scrivendo il codice. Gli esiti «normali» (codice sbagliato, scaduto, troppi tentativi)
-- tornano come risposta con ok = false e NON come errore: un errore annullerebbe anche il conteggio dei tentativi.
create or replace function public.accetta_piano(il_piano uuid, il_codice text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    io uuid := public.mia_persona();
    pi public.piani_rientro;
    m public.pratiche_morosita;
    o public.otp_piano;
    il_testo text := btrim(coalesce(il_codice, ''));
    oggi date := (now() at time zone 'Europe/Rome')::date;
    restano integer;
begin
    if io is null then
        raise exception 'Serve l''accesso' using errcode = '42501';
    end if;
    select * into pi from public.piani_rientro where id = il_piano for update;
    if not found then
        raise exception 'Piano non trovato' using errcode = 'P0002';
    end if;
    if not public.piano_e_mio(il_piano) then
        raise exception 'Questo piano non è tuo' using errcode = '42501';
    end if;
    if pi.respinto_il is not null or pi.sostituito_il is not null or pi.stato in ('respinto', 'sostituito', 'saltato', 'completato') then
        raise exception 'Questo piano non è più valido' using errcode = '22023';
    end if;
    if pi.accettato_il is not null then
        raise exception 'Il piano è già stato accettato' using errcode = '22023';
    end if;
    if pi.stato <> 'approvato' then
        raise exception 'Questo piano non è ancora pronto per essere accettato' using errcode = '22023';
    end if;
    select * into m from public.pratiche_morosita where id = pi.morosita_id;
    if m.chiusa_il is not null then
        raise exception 'La pratica è chiusa' using errcode = '22023';
    end if;
    if il_testo !~ '^[0-9]{6}$' then
        return jsonb_build_object('ok', false, 'errore', 'codice_non_valido', 'messaggio', 'Il codice ha 6 cifre');
    end if;
    select * into o from public.otp_piano
     where persona_id = io and piano_id = il_piano and usato_il is null and annullato_il is null
     for update;
    if not found then
        return jsonb_build_object('ok', false, 'errore', 'codice_non_richiesto', 'messaggio', 'Prima chiedi il codice');
    end if;
    if o.scade_il <= now() then
        update public.otp_piano set annullato_il = now() where id = o.id;
        return jsonb_build_object('ok', false, 'errore', 'codice_scaduto', 'messaggio', 'Il codice è scaduto: chiedine uno nuovo');
    end if;
    if o.tentativi >= o.max_tentativi then
        update public.otp_piano set annullato_il = now() where id = o.id;
        return jsonb_build_object('ok', false, 'errore', 'troppi_tentativi', 'messaggio', 'Troppi tentativi: chiedi un nuovo codice');
    end if;

    if extensions.crypt(il_testo, o.codice_hash) is distinct from o.codice_hash then
        restano := o.max_tentativi - (o.tentativi + 1);
        update public.otp_piano
           set tentativi = tentativi + 1,
               annullato_il = case when restano <= 0 then now() else null end
         where id = o.id;
        return jsonb_build_object('ok', false, 'errore', case when restano <= 0 then 'troppi_tentativi' else 'codice_errato' end,
                                  'restano', restano,
                                  'messaggio', case when restano <= 0 then 'Troppi tentativi: chiedi un nuovo codice'
                                                    else 'Il codice non è giusto' end);
    end if;

    update public.otp_piano set usato_il = now(), tentativi = tentativi + 1 where id = o.id;
    update public.piani_rientro
       set accettato_il = oggi, accettato_da = io, stato = 'attivo', aggiornato_il = now()
     where id = il_piano;
    insert into public.audit_log (attore_id, attore_email, azione, entita_tipo, entita_id, campo, dopo, motivo)
    values (io, public.email_attore(), 'piano_accettato', 'piano_rientro', il_piano, 'accettato_il', to_jsonb(oggi), 'Accettato con codice');
    return jsonb_build_object('ok', true, 'accettatoIl', oggi, 'pianoId', il_piano);
end;
$$;

-- Un nuovo piano sostituisce quello vivo della pratica: il vecchio passa a «sostituito», con il motivo.
-- (Era la 55_lotto5c_dilazione_richieste: qui cambia solo la parte «sostituisce il precedente».)
create or replace function public.proponi_piano(
    la_morosita uuid, le_rate integer, la_prima_scadenza date, la_nota text, l_importo numeric default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    m public.pratiche_morosita;
    nuovo uuid;
    residuo numeric;
    base numeric;
    i integer;
    scadenza date;
    vecchi uuid[];
begin
    if not (public.e_admin() or public.ha_funzione('gestore_pratica')) then
        raise exception 'La dilazione la concede il credit manager' using errcode = '42501';
    end if;
    select * into m from public.pratiche_morosita where id = la_morosita;
    if not found or m.chiusa_il is not null then
        raise exception 'Pratica non trovata o chiusa' using errcode = 'P0002';
    end if;
    if le_rate is null or le_rate < 1 then
        raise exception 'Quante rate?' using errcode = '22023';
    end if;
    if la_prima_scadenza is null or la_prima_scadenza <= current_date then
        raise exception 'La prima rata deve scadere dopo oggi' using errcode = '22023';
    end if;
    if exists (select 1 from public.piani_rientro p where p.morosita_id = la_morosita and p.stato = 'proposto') then
        raise exception 'C''è già un piano in attesa di decisione' using errcode = '23505';
    end if;
    residuo := coalesce(l_importo, m.importo - coalesce((select sum(r.importo) from public.recuperi r where r.morosita_id = la_morosita), 0));
    if residuo <= 0 then
        raise exception 'Non c''è niente da rientrare' using errcode = '22023';
    end if;

    -- Un solo piano attivo per pratica: quello nuovo prende il posto del precedente.
    select coalesce(array_agg(p.id), '{}') into vecchi
      from public.piani_rientro p where p.morosita_id = la_morosita and p.stato in ('approvato', 'attivo');
    update public.piani_rientro
       set stato = 'sostituito', sostituito_il = current_date, aggiornato_il = now(),
           motivo_sostituzione = 'Sostituito da un nuovo piano concordato il ' || to_char((now() at time zone 'Europe/Rome')::date, 'DD/MM/YYYY')
     where id = any (vecchi);
    update public.otp_piano set annullato_il = now()
     where piano_id = any (vecchi) and usato_il is null and annullato_il is null;

    -- Mandato del credit manager: il piano nasce approvato, senza seconda firma. L'inquilino lo accetta con il codice.
    insert into public.piani_rientro (morosita_id, proposto_da, proposto_il, n_rate, importo_totale, prima_scadenza, nota, stato, approvato_da, approvato_il)
    values (la_morosita, public.mia_persona(), now(), le_rate, residuo, la_prima_scadenza, la_nota, 'approvato', public.mia_persona(), now())
    returning id into nuovo;

    base := floor(residuo / le_rate);
    for i in 1..le_rate loop
        scadenza := (la_prima_scadenza + ((i - 1) || ' months')::interval)::date;
        insert into public.rate_rientro (piano_id, numero, scadenza, importo, stato)
        values (nuovo, i, scadenza, case when i = le_rate then residuo - base * (le_rate - 1) else base end, 'attesa');
    end loop;
    update public.pratiche_morosita set stato = 'piano_attivo', aggiornato_il = now() where id = la_morosita;
    return nuovo;
end;
$$;

revoke all on function public.richiedi_otp_piano(uuid) from public, anon;
grant execute on function public.richiedi_otp_piano(uuid) to authenticated;
revoke all on function public.accetta_piano(uuid, text) from public, anon;
grant execute on function public.accetta_piano(uuid, text) to authenticated;
revoke all on function public.proponi_piano(uuid, integer, date, text, numeric) from public, anon;
grant execute on function public.proponi_piano(uuid, integer, date, text, numeric) to authenticated;


-- ═════════════════════════════════════════════════════════════════════════════
-- 8. PREZZI E CODICI DEL LISTINO
--    P0, P4, CERT 49 € una tantum · P5 49 €/anno · P6 100 €/mese · P7 49 €/mese
--    P1 8% e P2 10% del canone (app inclusa) · P3 non ha prezzo: 12 mesi di segnalazione su rifiuto.
--    Si aggiornano solo le colonne del prezzo e del nome: ordine, attivo, provvigioni e dati bancari restano.
-- ═════════════════════════════════════════════════════════════════════════════
insert into public.prodotti (codice, nome, descrizione, per_cliente, modello_prezzo, percentuale_canone, prezzo, prezzo_annuo,
                             prezzo_mensile, quota_app_annua, garanzia, franchigia_mesi, incassa, attivo, ordine)
values
 ('P0',   'Istruttoria', 'Si paga sempre. Se è accettata, si scala dal prodotto che scegli (Gestione finanziaria del proprietario o di CRIA). Se è respinta, il contratto parte con la sola segnalazione.',
          'proprietario', 'una_tantum', null, 49, null, null, null, false, null, 'non_applicabile', true, 0),
 ('P1',   'Gestione finanziaria del proprietario', 'Incassi tu il canone e ogni mese segnali se è arrivato. Se l’inquilino non paga, interviene la garanzia.',
          'proprietario', 'percentuale_canone', 8, null, null, null, 0, true, 1, 'proprietario', true, 1),
 ('P2',   'Gestione finanziaria di CRIA', 'Incassa CRIA dall’inquilino e ti bonifica il canone. Non devi segnalare nulla. Se l’inquilino non paga, interviene la garanzia.',
          'proprietario', 'percentuale_canone', 10, null, null, null, 0, true, 1, 'cria', true, 3),
 ('P3',   'Segnalazione da istruttoria respinta', 'Mesi di sola segnalazione, pagati con l’istruttoria respinta. Segnali l’inquilino se non paga, senza garanzia.',
          'proprietario', 'una_tantum', null, null, null, null, null, false, null, 'proprietario', true, 5),
 ('P4',   'Interrogazione del database', 'Un’interrogazione sul candidato: semaforo e sintesi, oppure «non abbiamo informazioni».',
          'occasionale', 'una_tantum', null, 49, null, null, null, false, null, 'non_applicabile', true, 8),
 ('P5',   'Segnalazione diretta', 'Segnali i pagamenti e costruisci lo storico dell’inquilino. Senza garanzia, senza istruttoria.',
          'proprietario', 'abbonamento_annuo', null, null, 49, null, null, false, null, 'proprietario', true, 4),
 ('P6',   'Abbonamento agenzie', 'Abbonamento per interrogare il database mentre selezioni i candidati dei tuoi annunci.',
          'agenzia', 'abbonamento_mensile', null, null, null, 100, null, false, null, 'non_applicabile', true, 6),
 ('P7',   'Autocandidatura', 'Abbonamento: carichi ogni mese la ricevuta dell’affitto e il sistema la legge da solo.',
          'inquilino', 'abbonamento_mensile', null, null, null, 49, null, false, null, 'non_applicabile', true, 7),
 ('CERT', 'Certificato', 'Certificato CRIA dell’inquilino, con codice e QR per la verifica pubblica.',
          'inquilino', 'una_tantum', null, 49, null, null, null, false, null, 'non_applicabile', true, 9)
on conflict (codice) do update set
    nome = excluded.nome, descrizione = excluded.descrizione, per_cliente = excluded.per_cliente,
    modello_prezzo = excluded.modello_prezzo, percentuale_canone = excluded.percentuale_canone,
    prezzo = excluded.prezzo, prezzo_annuo = excluded.prezzo_annuo, prezzo_mensile = excluded.prezzo_mensile,
    quota_app_annua = excluded.quota_app_annua, garanzia = excluded.garanzia, franchigia_mesi = excluded.franchigia_mesi,
    incassa = excluded.incassa;

-- Le vendite di «Verifica» erano scritte sul codice P3: la verifica è P4.
update public.vendite set prodotto = 'P4' where prodotto = 'P3' and tipo = 'verifica';

-- ─── E4. P1E fuori dal listino ───────────────────────────────────────────────
-- Decisione del titolare (fase E, punto 4): P1E non è nel listino deciso e si
-- toglie. I contratti e le pratiche DI PROVA che lo usano passano a P1; se un
-- contratto o una pratica VERA lo usa, non si forza niente: P1E resta (con un
-- avviso) e la cosa va decisa a mano. Si può rieseguire senza danni.
do $$
declare
    reali integer;
begin
    if not exists (select 1 from public.prodotti where codice = 'P1E') then
        return; -- già tolto (o mai esistito): niente da fare
    end if;
    update public.contratti set prodotto = 'P1' where prodotto = 'P1E' and di_prova;
    update public.pratiche  set prodotto = 'P1' where prodotto = 'P1E' and di_prova;
    select (select count(*) from public.contratti where prodotto = 'P1E')
         + (select count(*) from public.pratiche  where prodotto = 'P1E') into reali;
    if reali > 0 then
        raise notice 'P1E NON tolto: lo usano ancora % contratti o pratiche veri. Va deciso a mano.', reali;
        return;
    end if;
    delete from public.prodotti where codice = 'P1E';
    insert into public.audit_log (attore_id, attore_email, azione, entita_tipo, entita_id, campo, prima, motivo)
    values (null, 'sistema', 'prodotto_tolto_dal_listino', 'prodotto', null, 'codice', to_jsonb('P1E'::text),
            'P1E non è nel listino deciso dal titolare (fase E)');
end $$;

-- P3: 12 mesi di segnalazione su rifiuto. Si scrive solo se la scheda del prodotto è ancora vuota
-- (se l'admin ha già scelto un altro numero dal pannello, resta il suo).
do $$
declare
    attuale integer;
    doc jsonb;
begin
    select contenuto, versione into doc, attuale from public.documenti_sito where chiave = 'prodotti' for update;
    doc := coalesce(doc, '{}'::jsonb);
    if nullif(doc -> 'modifiche' -> 'P3' ->> 'mesiSuRifiuto', '') is null then
        doc := doc || jsonb_build_object('modifiche', coalesce(doc -> 'modifiche', '{}'::jsonb)
                   || jsonb_build_object('P3', coalesce(doc -> 'modifiche' -> 'P3', '{}'::jsonb) || jsonb_build_object('mesiSuRifiuto', 12)));
        if attuale is null then
            insert into public.documenti_sito (chiave, contenuto, versione, aggiornato_di) values ('prodotti', doc, 1, 'sistema');
        else
            update public.documenti_sito set contenuto = doc, versione = attuale + 1, aggiornato_il = now(), aggiornato_di = 'sistema'
             where chiave = 'prodotti';
        end if;
    end if;
end $$;

-- «CRIA Verifica» costa quanto il prodotto P4 (prima leggeva il prezzo dal codice P3).
create or replace function public.chiedi_verifica(i_dati jsonb)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    nuova uuid;
    il_codice text;
    il_prezzo numeric;
    giorni integer;
begin
    if public.mia_persona() is null then
        raise exception 'Serve l''accesso' using errcode = '42501';
    end if;
    select p.prezzo into il_prezzo from public.prodotti p where p.codice = 'P4';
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
$$;
revoke all on function public.chiedi_verifica(jsonb) from public, anon;
grant execute on function public.chiedi_verifica(jsonb) to authenticated;


-- ═════════════════════════════════════════════════════════════════════════════
-- 6 e 7
--    6  giorni_contestazione = 5 è già nel database (43_ciclo_mensile.sql): qui non serve nulla.
--    7  segnalazione dopo il giorno 6: nessun indennizzo, confermato, nessuna modifica.
-- ═════════════════════════════════════════════════════════════════════════════

-- ═════════════════════════════════════════════════════════════════════════════
-- E3. LAVORI PROGRAMMATI (CRON)
--    Orari notturni confermati dal titolare (fase E, punto 3), già dedotti nei
--    commenti di 82_collaudo.sql. Gli orari sono UTC, come i cron esistenti.
--    cron.schedule sovrascrive per nome: si può rieseguire.
--    • cria-chiusura-mese: il giorno 12 alle 00:30, PRIMA di cria-apertura-pratiche
--      (00:40, 56_lotto5d): prima si chiudono i mesi non segnalati (regola dell'11),
--      poi si aprono le pratiche di morosità.
--    • cria-cancella-documenti: ogni notte alle 03:00 i documenti con la
--      conservazione scaduta (cancellare_il) si cancellano davvero.
--    Già programmati altrove (non si toccano): cria-apertura-pratiche (40 0 12 * *),
--    cria-bonifici-canoni (10 6 * * *), cria-pratiche-ritardo (15 6 * * *).
-- ═════════════════════════════════════════════════════════════════════════════
select cron.schedule('cria-chiusura-mese', '30 0 12 * *',
    $job$select public.chiudi_mesi_non_rilevati(to_char(now(), 'YYYY-MM'))$job$);
select cron.schedule('cria-cancella-documenti', '0 3 * * *',
    $job$select public.cancella_documenti_scaduti()$job$);
