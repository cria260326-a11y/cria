-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║  CRIA — 38_collaudo_prerequisiti.sql                                     ║
-- ║  Quello che i file 40–68 usano ma che nessun file creava PRIMA di loro.  ║
-- ║  Si esegue dopo 37_operativita.sql e prima di 40_letture_contratti.sql.  ║
-- ╚══════════════════════════════════════════════════════════════════════════╝
--
-- Trovato dal collaudo 3: installando lo schema del repo da zero c'erano 31
-- errori, tutti a catena da poche mancanze: colonne usate prima di essere
-- create (codice_demo, durata_testo, registrazione_*, storico_inquilini,
-- vendite.token, colonne di referenze), il valore 'non_rilevato' dell'enum
-- stato_pagamento, e due funzioni usate prima di essere definite
-- (referenze_dell_autocandidatura, note_interne_di).
--
-- Serve per installare DA ZERO senza errori. Sul database vero queste cose
-- quasi certamente esistono già (create a mano): il file usa solo «if not
-- exists» e «create or replace» con la stessa definizione dei file 40–48,
-- quindi lì non cambia nulla.  DA VERIFICARE SUL DATABASE VERO.
-- Il file 82_collaudo.sql ripete le sole colonne e il valore di enum che gli servono.
-- (L'enum è in un file a parte rispetto alle funzioni che lo usano: un valore
-- nuovo di enum si può usare solo dopo il commit del file che lo aggiunge.)

-- 1) Colonne usate da molte funzioni e da db/seed ma mai create dallo schema.
--    codice_demo = il nome corto con cui il dato compare nei mockup/seed
--    (le funzioni di lettura fanno coalesce(codice_demo, id::text)).
alter table public.contratti add column if not exists codice_demo text;
alter table public.immobili  add column if not exists codice_demo text;
alter table public.contratti add column if not exists durata_testo text;
alter table public.contratti add column if not exists registrazione_numero text;
alter table public.contratti add column if not exists registrazione_data date;
alter table public.contratti add column if not exists registrazione_ufficio text;
alter table public.contratti add column if not exists storico_inquilini jsonb default '[]'::jsonb;
alter table public.contratti add column if not exists di_prova boolean not null default false;
alter table public.immobili  add column if not exists di_prova boolean not null default false;
alter table public.immobili  add column if not exists inserito_il date;
alter table public.documenti add column if not exists di_prova boolean not null default false;
alter table public.conversazioni add column if not exists di_prova boolean not null default false;
--    token della vendita (usato da agenzia_contratti_elenco, da 68 in poi)
alter table public.vendite   add column if not exists token text;

-- 2) Valore dell'enum scritto dal cron «non segnalato» (43/57) e letto da 40/69/71.
alter type public.stato_pagamento add value if not exists 'non_rilevato';

-- Colonne di referenze che 48 aggiunge dopo che 47 le usa.
alter table public.referenze add column if not exists token text;
alter table public.referenze add column if not exists tentativi jsonb not null default '[]'::jsonb;
alter table public.referenze add column if not exists replica jsonb;
alter table public.referenze add column if not exists inquilino text;
alter table public.referenze add column if not exists di_prova boolean not null default false;

-- La funzione di 48, spostata prima perché 47 la chiama.
-- da 48_note_referenze.sql
create or replace function public.referenze_dell_autocandidatura(l_autocandidatura uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object(
        'id', r.id, 'token', r.token, 'inquilino', r.inquilino,
        'proprietario', jsonb_build_object('nome', r.nome, 'email', r.email, 'telefono', r.telefono),
        'immobile', r.immobile,
        'dal', to_char(r.dal, 'YYYY-MM'), 'al', to_char(r.al, 'YYYY-MM'),
        'richiestaIl', r.chiesta_il::date,
        'stato', case r.stato when 'contattata' then 'in_attesa' when 'risposta' then coalesce(r.giudizio, 'confermata') else r.stato end,
        'risposta', r.risposta, 'replica', r.replica, 'tentativi', r.tentativi
    ) order by r.creato_il), '[]'::jsonb)
    from public.referenze r
    where r.autocandidatura_id = l_autocandidatura;
$$;
revoke all on function public.referenze_dell_autocandidatura(uuid) from public, anon;
grant execute on function public.referenze_dell_autocandidatura(uuid) to authenticated;


-- Di 40, usata da note_interne_di.
create or replace function public.id_con_account(p public.persone)
returns text
language sql
immutable
set search_path = ''
as $$
    select case when p.utente_id is null then null else coalesce(p.codice_demo, p.id::text) end;
$$;

-- Anche questa è di 48, ma la chiama 45 (garanzia_visibile).
alter table public.note_interne add column if not exists di_prova boolean not null default false;
create or replace function public.note_interne_di(l_entita text, l_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select case when not public.e_interno() then '[]'::jsonb else coalesce(jsonb_agg(jsonb_build_object(
        'id', n.id, 'il', n.il::date, 'testo', n.testo,
        'autore', (select public.id_con_account(p) from public.persone p where p.id = n.autore_id)
    ) order by n.il), '[]'::jsonb) end
    from public.note_interne n
    where n.entita_tipo = l_entita and n.entita_id = l_id;
$$;
revoke all on function public.note_interne_di(text, uuid) from public, anon;
grant execute on function public.note_interne_di(text, uuid) to authenticated;

-- 3) Unicità. «add column if not exists … unique» non fa nulla se la colonna c'era già:
--    qui si crea l'indice unico solo dove manca e solo se i dati lo permettono
--    (con doppioni esistenti non crea nulla e avvisa, invece di fermare il file).
do $$
declare
    x record;
    esiste boolean;
    doppi boolean;
begin
    for x in select * from (values
        ('contratti', 'codice_demo'), ('immobili', 'codice_demo'),
        ('vendite', 'token'), ('referenze', 'token')) v(tabella, colonna)
    loop
        select exists (
            select 1 from pg_index i
              join pg_attribute a on a.attrelid = i.indrelid and a.attnum = i.indkey[0]
             where i.indrelid = ('public.' || x.tabella)::regclass
               and i.indisunique and i.indnatts = 1 and i.indpred is null and a.attname = x.colonna
        ) into esiste;
        if esiste then continue; end if;
        execute format('select exists (select 1 from public.%I where %I is not null group by %I having count(*) > 1)',
                       x.tabella, x.colonna, x.colonna) into doppi;
        if doppi then
            raise notice 'public.%.% ha valori doppi: indice unico non creato, vanno sistemati a mano', x.tabella, x.colonna;
        else
            execute format('create unique index if not exists %I on public.%I (%I)',
                           x.tabella || '_' || x.colonna || '_key', x.tabella, x.colonna);
        end if;
    end loop;
end $$;
