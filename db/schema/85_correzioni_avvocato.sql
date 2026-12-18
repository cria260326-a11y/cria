-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║  CRIA — 85_correzioni_avvocato.sql                                       ║
-- ║  Correzione G: l'avvocato non vedeva le pratiche rosse a lui affidate.   ║
-- ║  Si può rieseguire.                                                      ║
-- ╚══════════════════════════════════════════════════════════════════════════╝
--
-- IL BUG (prova dal vivo): pratica «passata_al_legale», affidata all'avvocato
-- (ultimo elemento di dati.passaggiLegale con decisione «passata» e il suo
-- avvocatoId). La Panoramica (avvocato_riepilogo) la contava, la pagina
-- «Pratiche rosse» diceva «Nessuna pratica affidata».
--   1. garanzia_visibile() dava le pratiche solo agli interni e alle parti del
--      contratto: l'avvocato ne riceveva 0.
--   2. contratti_visibili() non gli dava nemmeno il contratto della pratica, e il
--      pannello scarta le pratiche senza contratto: anche correggendo solo il
--      punto 1 la lista sarebbe rimasta vuota.
-- LA CORREZIONE: l'avvocato vede le pratiche a lui affidate
-- (avvocato_della_pratica, file 74) e SOLO quelle, con il loro contratto. Gli
-- indennizzi restano solo a interni e parti. Le note interne restano nascoste
-- (note_interne_di le dà solo agli interni). Per tutti gli altri non cambia niente.
-- Le due funzioni sono quelle più recenti (45 e 40) con la sola aggiunta indicata.

-- ─── Pratiche di morosità (da 45_garanzia_letture.sql) ──────────────────────
create or replace function public.garanzia_visibile()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with viste as (
        select m.*, c.codice_demo as contratto_codice,
               -- «piena»: interni e parti del contratto (come prima). L'avvocato vede la pratica, non gli indennizzi.
               (public.e_interno()
                or exists (select 1 from public.posizioni p
                            where p.contratto_id = m.contratto_id and p.persona_id = public.mia_persona() and p.al is null)) as piena
        from public.pratiche_morosita m
        join public.contratti c on c.id = m.contratto_id
        where public.e_interno()
           or exists (select 1 from public.posizioni p
                       where p.contratto_id = m.contratto_id and p.persona_id = public.mia_persona() and p.al is null)
           -- Correzione G: l'avvocato a cui la pratica è affidata (ultimo passaggio al legale deciso). Solo quelle.
           or public.avvocato_della_pratica(m.id)
    )
    select jsonb_build_object(
        'pratiche', (
            select coalesce(jsonb_agg(
                coalesce(m.dati, '{}'::jsonb) || jsonb_build_object(
                    'id', coalesce(m.codice, m.id::text),
                    'morositaDb', m.id,
                    'contrattoId', coalesce(m.contratto_codice, m.contratto_id::text),
                    'mesi', coalesce(to_jsonb(m.mesi), '[]'::jsonb),
                    'importo', m.importo,
                    'apertaIl', m.aperta_il,
                    'chiusaIl', m.chiusa_il,
                    'esito', m.esito,
                    'gestoreId', (select public.id_con_account(p) from public.persone p where p.id = m.gestore_id),
                    'assegnataIl', m.assegnata_il,
                    'primoContattoIl', m.primo_contatto_il,
                    'note', public.note_interne_di('morosita', m.id),
                    'contatti', (
                        select coalesce(jsonb_agg(jsonb_build_object(
                            'id', t.id, 'il', t.il::date, 'ora', to_char(t.il, 'HH24:MI'),
                            'canale', t.canale, 'esito', t.esito, 'nota', t.nota,
                            'registratoDa', (select public.id_con_account(p) from public.persone p where p.id = t.da_persona)
                        ) order by t.il), '[]'::jsonb)
                        from public.contatti_morosita t where t.morosita_id = m.id
                    ),
                    'piani', (
                        select coalesce(jsonb_agg(jsonb_build_object(
                            'id', pi.id, 'propostoDa', (select public.id_con_account(p) from public.persone p where p.id = pi.proposto_da),
                            'propostoIl', pi.proposto_il::date, 'nota', pi.nota,
                            'approvatoDa', (select public.id_con_account(p) from public.persone p where p.id = pi.approvato_da),
                            'approvatoIl', pi.approvato_il::date,
                            'respintoIl', pi.respinto_il::date, 'accettatoIl', pi.accettato_il, 'sostituitoIl', pi.sostituito_il,
                            'motivoRespinta', pi.motivo,
                            'rate', (select coalesce(jsonb_agg(jsonb_build_object(
                                        'n', r.numero, 'scadenza', r.scadenza, 'importo', r.importo, 'pagataIl', r.pagata_il
                                     ) order by r.numero), '[]'::jsonb)
                                     from public.rate_rientro r where r.piano_id = pi.id)
                        ) order by pi.proposto_il), '[]'::jsonb)
                        from public.piani_rientro pi where pi.morosita_id = m.id
                    )
                ) order by m.aperta_il desc), '[]'::jsonb)
            from viste m
        ),
        'indennizzi', (
            select coalesce(jsonb_agg(jsonb_build_object(
                'id', i.id,
                'praticaId', (select coalesce(m2.codice, m2.id::text) from public.pratiche_morosita m2 where m2.id = i.morosita_id),
                'contrattoId', (select coalesce(c2.codice_demo, c2.id::text)
                                  from public.pratiche_morosita m3 join public.contratti c2 on c2.id = m3.contratto_id
                                 where m3.id = i.morosita_id),
                'mese', i.mese,
                'importo', i.importo,
                'stato', i.stato,
                'notaIstruttoria', i.nota_istruttoria,
                'dispostoDa', (select public.id_con_account(p) from public.persone p where p.id = i.disposto_da),
                'dispostoIl', i.disposto_il::date,
                'autorizzatoDa', (select public.id_con_account(p) from public.persone p where p.id = i.autorizzato_da),
                'autorizzatoIl', i.autorizzato_il::date,
                'eseguitoDa', (select public.id_con_account(p) from public.persone p where p.id = i.eseguito_da),
                'eseguitoIl', i.eseguito_il,
                'riferimento', i.riferimento
            ) order by i.creato_il), '[]'::jsonb)
            from public.indennizzi i
            where i.morosita_id in (select id from viste where piena)
        )
    );
$$;

revoke all on function public.garanzia_visibile() from public, anon;
grant execute on function public.garanzia_visibile() to authenticated;

-- ─── Contratti (da 40_letture_contratti.sql) ────────────────────────────────
create or replace function public.contratti_visibili()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce(jsonb_agg(riga order by riga->>'inizio'), '[]'::jsonb)
    from (
        select jsonb_build_object(
            'id', coalesce(k.codice_demo, k.id::text),
            'contrattoDb', k.id,
            'codiceUnivoco', k.codice,
            'prodotto', k.prodotto,
            'canone', k.canone,
            'deposito', k.deposito,
            'inizio', k.data_inizio,
            'fine', k.data_fine,
            'durata', k.durata_testo,
            'attivoDal', to_char(k.attivo_dal, 'YYYY-MM'),
            'stato', k.stato,
            'registrazione', case when k.registrazione_numero is null then null else jsonb_build_object(
                'numero', k.registrazione_numero, 'data', k.registrazione_data, 'ufficio', k.registrazione_ufficio
            ) end,
            'storicoInquilini', coalesce(k.storico_inquilini, '[]'::jsonb),
            'immobile', jsonb_build_object(
                'id', coalesce(i.codice_demo, i.id::text), 'immobileDb', i.id, 'codice', i.codice,
                'indirizzo', i.indirizzo, 'cap', i.cap, 'citta', i.citta, 'provincia', i.provincia,
                'lat', i.latitudine, 'lng', i.longitudine, 'tipologia', i.tipologia, 'mq', i.mq,
                'catasto', i.catastale->>'descrizione'
            ),
            'locatore', public.parte_del_contratto(k.id, 'locatore'),
            'conduttore', public.parte_del_contratto(k.id, 'conduttore'),
            'posizioni', (
                select coalesce(jsonb_agg(jsonb_build_object(
                    'verso', p.verso, 'personaId', public.id_con_account(pe), 'soggettoId', pe.codice_demo,
                    'nome', public.nome_persona(pe), 'dal', p.dal, 'al', p.al
                ) order by p.verso), '[]'::jsonb)
                from public.posizioni p join public.persone pe on pe.id = p.persona_id
                where p.contratto_id = k.id
            ),
            'mesi', public.mesi_del_contratto(k.id)
        ) as riga
        from public.contratti k
        join public.immobili i on i.id = k.immobile_id
        where public.e_interno()
           or exists (select 1 from public.posizioni p
                       where p.contratto_id = k.id and p.persona_id = public.mia_persona())
           or exists (select 1 from public.titolarita t
                       where t.immobile_id = k.immobile_id and t.persona_id = public.mia_persona() and t.al is null)
           -- Correzione G: il contratto di una pratica affidata all'avvocato che guarda (serve al pannello per
           -- comporre la pratica). Recapiti delle parti: come per tutti i non interni (parte_del_contratto).
           or exists (select 1 from public.pratiche_morosita m
                       where m.contratto_id = k.id and public.avvocato_della_pratica(m.id))
    ) x;
$$;

revoke all on function public.contratti_visibili() from public, anon;
grant execute on function public.contratti_visibili() to authenticated;
