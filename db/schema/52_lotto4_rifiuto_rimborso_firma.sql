-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║  CRIA — 52_lotto4_rifiuto_rimborso_firma.sql                             ║
-- ║  Ingresso e istruttoria: il rifiuto diventa P3, il resto dell'istruttoria║
-- ║  si rimborsa, il modo di firma lo decide solo il reparto legale.         ║
-- ║  Si esegue dopo 51_registro_letture.sql. Si può rieseguire.              ║
-- ╚══════════════════════════════════════════════════════════════════════════╝
--
-- 1. DELIBERA. Una pratica respinta non si perde: diventa una segnalazione
--    (P3) per i mesi scritti nella scheda del P3. I mesi si congelano sulla
--    pratica nel momento della delibera, così un cambio successivo del listino
--    non tocca chi è già stato respinto.
--
-- 2. RIMBORSO. Quando il proprietario paga il prodotto, l'istruttoria già
--    pagata si scala (se la scheda lo prevede) e il resto si rimborsa. L'importo
--    lo manda la schermata di pagamento: qui si controlla che non superi quello
--    che l'istruttoria è costata. Il bonifico lo dispone e lo autorizza chi ne
--    ha il compito, in due persone diverse come per ogni uscita.
--
-- 3. FIRMA. Come si firma il contratto (cartacea o digitale) lo decide il reparto
--    legale e nessun altro. La regola sta nel database, non solo nella
--    schermata: un trigger blocca ogni cambio che non venga da lui o dall'admin.

-- ─── 1 e 2. Delibera e avanzamento ───────────────────────────────────────────
create or replace function public.delibera_pratica(la_pratica uuid, l_esito text, la_nota text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    p public.pratiche;
    mesi_p3 integer;
begin
    if not (public.e_admin() or public.ha_funzione('istruttoria') or public.ha_funzione('responsabile_operativo')) then
        raise exception 'La delibera la fa l''istruttoria' using errcode = '42501';
    end if;
    select * into p from public.pratiche where id = la_pratica;
    if not found then
        raise exception 'Pratica non trovata' using errcode = 'P0002';
    end if;
    -- Chi ha portato il cliente non delibera la sua pratica (§13.4).
    if p.commerciale_id is not null and p.commerciale_id = public.mia_persona() then
        raise exception 'Chi ha portato il cliente non delibera la sua pratica' using errcode = '42501';
    end if;
    if l_esito not in ('approvata', 'respinta') then
        raise exception 'Si approva o si respinge' using errcode = '22023';
    end if;
    if coalesce(length(trim(la_nota)), 0) < 5 then
        raise exception 'Serve la motivazione della delibera' using errcode = '22023';
    end if;

    -- I mesi di segnalazione del P3 stanno nella scheda del prodotto; vuoti
    -- vuol dire «da decidere» e restano vuoti anche sulla pratica.
    select nullif(d.contenuto -> 'modifiche' -> 'P3' ->> 'mesiSuRifiuto', '')::integer
      into mesi_p3
      from public.documenti_sito d
     where d.chiave = 'prodotti';

    update public.pratiche
       set stato = case when l_esito = 'approvata' then 'in_attesa_pagamento' else 'respinta' end::public.stato_pratica,
           esito = l_esito,
           motivo_esito = trim(la_nota),
           conclusa_il = case when l_esito = 'respinta' then now() else conclusa_il end,
           dati = coalesce(dati, '{}'::jsonb)
               || jsonb_build_object('istruttoria', jsonb_build_object(
                      'conclusaIl', current_date, 'esito', l_esito, 'nota', trim(la_nota),
                      'deliberataDa', public.nome_persona((select p2 from public.persone p2 where p2.id = public.mia_persona()))
                  ))
               || case when l_esito = 'respinta'
                       then jsonb_build_object('segnalazione', jsonb_build_object(
                                'prodotto', 'P3', 'mesi', mesi_p3, 'dal', current_date))
                       else '{}'::jsonb end,
           aggiornato_il = now()
     where id = la_pratica;
end;
$$;

create or replace function public.avanza_pratica(la_pratica uuid, il_nuovo_stato text, i_cambi jsonb default '{}'::jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    p public.pratiche;
    sua boolean;
    rimborso numeric;
    massimo numeric;
begin
    select * into p from public.pratiche where id = la_pratica;
    if not found then
        raise exception 'Pratica non trovata' using errcode = 'P0002';
    end if;
    sua := p.persona_id = public.mia_persona();
    if not (public.e_interno() or sua) then
        raise exception 'Questa pratica non è tua' using errcode = '42501';
    end if;
    -- Il cliente può pagare e firmare; l'istruttoria e il resto sono di CRIA.
    if not public.e_interno() and il_nuovo_stato not in ('pagamento', 'firma', 'attiva', 'documenti') then
        raise exception 'Questo passaggio lo fa CRIA' using errcode = '42501';
    end if;

    -- Il rimborso del resto dell'istruttoria non supera quello che era stato pagato.
    rimborso := nullif(i_cambi #>> '{pagamento,rimborso,importo}', '')::numeric;
    if rimborso is not null then
        if rimborso <= 0 then
            raise exception 'Il rimborso deve essere positivo' using errcode = '22023';
        end if;
        massimo := coalesce(
            nullif(p.dati ->> 'quotaImporto', '')::numeric,
            (select nullif(d.contenuto -> 'modifiche' -> 'P0' ->> 'prezzo', '')::numeric
               from public.documenti_sito d where d.chiave = 'prodotti')
        );
        if massimo is not null and rimborso > massimo then
            raise exception 'Il rimborso non può superare l''istruttoria pagata' using errcode = '22023';
        end if;
    end if;

    update public.pratiche
       set stato = public.stato_pratica_lungo(il_nuovo_stato),
           dati = coalesce(dati, '{}'::jsonb) || coalesce(i_cambi, '{}'::jsonb),
           quota_pagata_il = coalesce((i_cambi->>'quotaPagataIl')::date, quota_pagata_il),
           pagata_il = coalesce((i_cambi->'pagamento'->>'pagataIl')::date, pagata_il),
           importo_pagato = coalesce((i_cambi->'pagamento'->>'importo')::numeric, importo_pagato),
           conclusa_il = case when il_nuovo_stato in ('attiva', 'respinta', 'chiusa') then now() else conclusa_il end,
           aggiornato_il = now()
     where id = la_pratica;
end;
$$;

revoke all on function public.delibera_pratica(uuid, text, text) from public, anon;
grant execute on function public.delibera_pratica(uuid, text, text) to authenticated;
revoke all on function public.avanza_pratica(uuid, text, jsonb) from public, anon;
grant execute on function public.avanza_pratica(uuid, text, jsonb) to authenticated;

-- ─── 3. Il modo di firma lo decide il legale ─────────────────────────────────
create or replace function public.imposta_firma_prodotto(il_codice text, il_valore text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    attuale integer;
    doc jsonb;
begin
    if not (public.e_admin() or public.ha_funzione('resp_legale')) then
        raise exception 'Come si firma il contratto lo decide il reparto legale' using errcode = '42501';
    end if;
    if il_codice is null or il_codice !~ '^[A-Z][A-Z0-9]{0,7}$' then
        raise exception 'Prodotto non valido' using errcode = '22023';
    end if;
    if il_valore is not null and il_valore not in ('cartacea', 'digitale') then
        raise exception 'Si firma in modo cartaceo o digitale' using errcode = '22023';
    end if;

    select contenuto, versione into doc, attuale
      from public.documenti_sito where chiave = 'prodotti' for update;
    doc := coalesce(doc, '{}'::jsonb);
    doc := doc
        || jsonb_build_object('modifiche', coalesce(doc -> 'modifiche', '{}'::jsonb)
               || jsonb_build_object(il_codice, coalesce(doc -> 'modifiche' -> il_codice, '{}'::jsonb)
                      || jsonb_build_object('firmaContratto', il_valore)))
        || jsonb_build_object('registro', jsonb_path_query_array(
               jsonb_build_array(jsonb_build_object(
                   'il', current_date, 'da', public.email_attore(), 'codice', il_codice,
                   'azione', 'modificato', 'campi', jsonb_build_array('firmaContratto')))
               || coalesce(doc -> 'registro', '[]'::jsonb),
               '$[0 to 199]'));

    if attuale is null then
        insert into public.documenti_sito (chiave, contenuto, versione, aggiornato_di)
        values ('prodotti', doc, 1, public.email_attore());
    else
        update public.documenti_sito
           set contenuto = doc, versione = attuale + 1,
               aggiornato_il = now(), aggiornato_di = public.email_attore()
         where chiave = 'prodotti';
    end if;
end;
$$;

revoke all on function public.imposta_firma_prodotto(text, text) from public, anon;
grant execute on function public.imposta_firma_prodotto(text, text) to authenticated;

-- Il blocco vero: dal documento dei prodotti il modo di firma non cambia se
-- non lo cambia il legale (o l'admin), qualunque strada si usi per salvare.
create or replace function public.firma_solo_legale()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    prima jsonb;
    dopo jsonb;
begin
    if new.chiave <> 'prodotti' then
        return new;
    end if;
    select coalesce(jsonb_object_agg(t.k, t.v -> 'firmaContratto'), '{}'::jsonb) into dopo
      from jsonb_each(coalesce(new.contenuto -> 'modifiche', '{}'::jsonb)) as t(k, v);
    select coalesce(jsonb_object_agg(t.k, t.v -> 'firmaContratto'), '{}'::jsonb) into prima
      from jsonb_each(case when tg_op = 'UPDATE' then coalesce(old.contenuto -> 'modifiche', '{}'::jsonb) else '{}'::jsonb end) as t(k, v);
    -- Un prodotto senza modo di firma e uno con «null» sono la stessa cosa.
    select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into dopo from jsonb_each(dopo) as t(k, v) where v <> 'null'::jsonb;
    select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into prima from jsonb_each(prima) as t(k, v) where v <> 'null'::jsonb;
    if dopo is distinct from prima and not (public.e_admin() or public.ha_funzione('resp_legale')) then
        raise exception 'Come si firma il contratto lo decide il reparto legale' using errcode = '42501';
    end if;
    return new;
end;
$$;

drop trigger if exists documenti_sito_firma on public.documenti_sito;
create trigger documenti_sito_firma
    before insert or update on public.documenti_sito
    for each row execute function public.firma_solo_legale();
