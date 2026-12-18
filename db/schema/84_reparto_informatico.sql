-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║  CRIA — 84_reparto_informatico.sql                                       ║
-- ║  Il reparto informatico: la sentinella che prova ogni blocco della       ║
-- ║  piattaforma ogni 15 minuti, i registri (interventi, accessi,            ║
-- ║  operazioni), lo stato dei backup, l'impronta dei documenti, il          ║
-- ║  riepilogo di chiusura giornata e i nomi parlanti dei file.              ║
-- ║  Decisioni del titolare, fase F. Si può rieseguire senza danni.          ║
-- ╚══════════════════════════════════════════════════════════════════════════╝
--
-- CHI VEDE: lo decide l'amministrazione con le regole di visibilità
-- (sezione 1b); all'inizio leggono il tecnico (funzione 'it'), l'admin e,
-- per i registri, il DPO. Gli avvisi di guasto partono su tutti i canali:
-- email e SMS (nella coda `coda_invii`, finché non c'è un fornitore che
-- spedisce davvero), notifica in app (`notifiche`) e riquadro rosso nel
-- cruscotto del pannello.

-- ═════════════════════════════════════════════════════════════════════════════
-- 0. CONTROLLO PRELIMINARE (database vero)
--    Il database vero può avere tabelle che non stanno nei file del repo (es.
--    public.reparti, i reparti aziendali). Questo file non tocca MAI tabelle che
--    non sono sue. Se una delle tabelle che crea esiste già con un'altra
--    struttura, si ferma subito con un messaggio chiaro, prima di cambiare
--    qualunque cosa.
-- ═════════════════════════════════════════════════════════════════════════════
do $$
declare
    t record;
    mancano text := '';
begin
    for t in
        select * from (values
            ('blocchi_controllo', 'ordine'), ('registro_interventi', 'operatore_nome'), ('registro_accessi', 'persona_nome'),
            ('stato_blocchi', 'controllato_il'), ('stato_blocchi_storia', 'a_stato'), ('stato_backup', 'eseguito_il'),
            ('registro_operazioni', 'operazione'), ('riepilogo_giornata', 'documenti_caricati'),
            ('file_cancellati', 'percorso'), ('config_invio_coda', 'segreto')
        ) v(tabella, colonna)
    loop
        if to_regclass('public.' || t.tabella) is not null
           and not exists (select 1 from information_schema.columns c
                            where c.table_schema = 'public' and c.table_name = t.tabella and c.column_name = t.colonna) then
            mancano := mancano || ' ' || t.tabella;
        end if;
    end loop;
    if mancano <> '' then
        raise exception 'Nel database esistono già tabelle con lo stesso nome ma un''altra struttura:%. Il file 84 non le tocca: va deciso a mano.', mancano;
    end if;
end $$;

-- ═════════════════════════════════════════════════════════════════════════════
-- 1. I BLOCCHI DI CONTROLLO
--    Ogni blocco è un pezzo della piattaforma che la sentinella prova da solo.
--    Si chiamano «blocchi_controllo» e NON «reparti»: nel database vero
--    public.reparti esiste già (i reparti aziendali) e questo file non la tocca.
-- ═════════════════════════════════════════════════════════════════════════════
create table if not exists public.blocchi_controllo (
    codice      text primary key,
    nome        text not null,
    descrizione text,
    ordine      integer not null default 100
);
alter table public.blocchi_controllo enable row level security;
revoke all on public.blocchi_controllo from public, anon, authenticated;

insert into public.blocchi_controllo (codice, nome, descrizione, ordine) values
    ('anagrafiche',      'Anagrafiche',                 'Persone, ruoli e posizioni sui contratti', 10),
    ('contratti',        'Contratti e immobili',        'Contratti, immobili e titolarità', 20),
    ('ciclo_mensile',    'Ciclo mensile e segnalazioni','Canoni del mese, segnalazioni, contestazioni e chiusura del mese', 30),
    ('garanzia',         'Garanzia e morosità',         'Pratiche di morosità, indennizzi e piani di rientro', 40),
    ('pagamenti',        'Pagamenti e bonifici',        'Movimenti di banca e bonifici in uscita', 50),
    ('documenti',        'Documenti',                   'Il magazzino dei file e le regole di conservazione', 60),
    ('certificati',      'Certificati e verifiche',     'Certificati, verifica pubblica e richieste di verifica', 70),
    ('commerciale',      'Agenzie e commerciale',       'Agenzie convenzionate, vendite e provvigioni', 80),
    ('comunicazioni',    'Comunicazioni',               'Notifiche, coda degli invii email/SMS', 90),
    ('lavori_automatici','Lavori automatici (cron)',    'I lavori notturni e periodici programmati', 100),
    ('backup',           'Backup',                      'Le due copie giornaliere: cloud e PC del reparto tecnico', 110)
on conflict (codice) do update set nome = excluded.nome, descrizione = excluded.descrizione, ordine = excluded.ordine;

-- ═════════════════════════════════════════════════════════════════════════════
-- 1b. CHI LEGGE I REGISTRI: lo decide l'amministrazione
--    Decisione del titolare: l'accesso ai registri IT non è fisso nel codice.
--    Si usa la stessa tabella di pratiche e documenti (50_visibilita.sql,
--    visibilita_regole) e la stessa pagina «Visibilità e accessi» del pannello,
--    ma per queste voci decide l'ADMIN DA SOLO (senza il DPO). Quattro voci nuove:
--      registro_operazioni, registro_accessi, registro_interventi, cruscotto_it
--      (cruscotto_it = stato dei blocchi, storia, backup, riepilogo di giornata)
--    Livelli che contano qui: tutto_lettura (legge) e tutto_modifica (legge e,
--    per il registro interventi, scrive). Gli altri livelli valgono «nessuno».
--    L'admin legge sempre. Valori di partenza: IT e DPO leggono i tre registri;
--    IT scrive gli interventi e vede il cruscotto; tutte le altre funzioni nessuno.
--    Rieseguire il file NON cambia le regole già modificate dall'amministrazione.
-- ═════════════════════════════════════════════════════════════════════════════
do $$
declare n text;
begin
    for n in
        select c.conname from pg_constraint c
         where c.conrelid = 'public.visibilita_regole'::regclass and c.contype = 'c'
           and pg_get_constraintdef(c.oid) ilike '%dato%'
    loop
        execute format('alter table public.visibilita_regole drop constraint %I', n);
    end loop;
    alter table public.visibilita_regole add constraint visibilita_regole_dato_check check (dato in (
        'pratiche', 'documenti', 'registro_operazioni', 'registro_accessi', 'registro_interventi', 'cruscotto_it'));
end $$;

insert into public.visibilita_regole (dato, funzione, livello)
select d.dato, f.funzione,
       case
           when f.funzione = 'it' and d.dato = 'registro_interventi' then 'tutto_modifica'
           when f.funzione = 'it' then 'tutto_lettura'
           when f.funzione = 'dpo' and d.dato <> 'cruscotto_it' then 'tutto_lettura'
           else 'nessuno'
       end
  from (values ('registro_operazioni'), ('registro_accessi'), ('registro_interventi'), ('cruscotto_it')) d(dato)
 cross join (select distinct v.funzione from public.visibilita_regole v where v.dato = 'pratiche') f
on conflict (dato, funzione) do nothing;

-- Decisione del titolare: per le quattro voci dei registri IT la regola la
-- decide l'ADMIN DA SOLO, senza approvazione del DPO. Le altre voci (pratiche,
-- documenti) restano con «l'admin propone, il DPO approva».
-- proponi_visibilita (file 50) è ridefinita qui con lo stesso comportamento di
-- prima per le altre voci; per le voci IT la regola cambia subito e la proposta
-- resta nello storico come «approvata», con il motivo dell'admin.
create or replace function public.voce_registro_it(il_dato text)
returns boolean
language sql
immutable
set search_path = ''
as $$
    select il_dato in ('registro_operazioni', 'registro_accessi', 'registro_interventi', 'cruscotto_it');
$$;
revoke all on function public.voce_registro_it(text) from public, anon;
grant execute on function public.voce_registro_it(text) to authenticated;

create or replace function public.proponi_visibilita(il_dato text, la_funzione text, il_livello text, il_motivo text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare attuale text; nuovo bigint; subito boolean := public.voce_registro_it(il_dato);
begin
    if not public.e_admin() then raise exception 'Solo il super admin può proporre una regola'; end if;
    select livello into attuale from public.visibilita_regole where dato = il_dato and funzione = la_funzione;
    if attuale is null then raise exception 'Regola inesistente: %/%', il_dato, la_funzione; end if;
    insert into public.visibilita_proposte (dato, funzione, livello_attuale, livello_proposto, motivo, proposta_da,
                                            stato, deciso_il, motivo_decisione)
    values (il_dato, la_funzione, attuale, il_livello, il_motivo, public.mia_persona(),
            case when subito then 'approvata' else 'in_attesa' end,
            case when subito then now() end,
            case when subito then 'Registri IT: decide l''admin da solo (decisione del titolare)' end)
    returning id into nuovo;
    if subito then
        update public.visibilita_regole set livello = il_livello, attiva_dal = now()
         where dato = il_dato and funzione = la_funzione;
    end if;
    insert into public.audit_log (attore_id, attore_email, azione, entita_tipo, campo, prima, dopo, motivo)
    values (public.mia_persona(), public.email_attore(),
            case when subito then 'visibilita_decisa_admin' else 'visibilita_proposta' end,
            'visibilita_regola', il_dato||'/'||la_funzione, to_jsonb(attuale), to_jsonb(il_livello), il_motivo);
    return nuovo;
end $$;
revoke all on function public.proponi_visibilita(text,text,text,text) from public, anon;
grant execute on function public.proponi_visibilita(text,text,text,text) to authenticated;

-- Proposte IT rimaste «in attesa» da prima di questa regola: le decide l'admin, non il DPO.
create or replace function public.decidi_visibilita(la_proposta bigint, approva boolean, il_motivo text)
returns void language plpgsql security definer set search_path = '' as $$
declare p public.visibilita_proposte;
begin
    select * into p from public.visibilita_proposte where id = la_proposta and stato = 'in_attesa' for update;
    if not found then raise exception 'Proposta non trovata o già decisa'; end if;
    if public.voce_registro_it(p.dato) then
        if not public.e_admin() then raise exception 'Per i registri IT decide l''admin'; end if;
    else
        if not public.ha_funzione('dpo') then raise exception 'Solo il DPO può decidere'; end if;
        if p.proposta_da = public.mia_persona() then raise exception 'Non puoi decidere una tua proposta'; end if;
    end if;
    update public.visibilita_proposte
       set stato = case when approva then 'approvata' else 'respinta' end,
           deciso_da = case when p.proposta_da = public.mia_persona() then null else public.mia_persona() end,
           deciso_il = now(), motivo_decisione = il_motivo
     where id = la_proposta;
    if approva then
        update public.visibilita_regole set livello = p.livello_proposto, attiva_dal = now()
         where dato = p.dato and funzione = p.funzione;
    end if;
    insert into public.audit_log (attore_id, attore_email, azione, entita_tipo, campo, prima, dopo, motivo)
    values (public.mia_persona(), public.email_attore(),
            case when approva then 'visibilita_approvata' else 'visibilita_respinta' end,
            'visibilita_regola', p.dato||'/'||p.funzione, to_jsonb(p.livello_attuale), to_jsonb(p.livello_proposto), il_motivo);
end $$;
revoke all on function public.decidi_visibilita(bigint,boolean,text) from public, anon;
grant execute on function public.decidi_visibilita(bigint,boolean,text) to authenticated;

-- Chi guarda può leggere (o scrivere) questo registro?
create or replace function public.puo_leggere_registro(il_dato text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select public.e_admin() or exists (
        select 1 from public.ruoli r
          join public.visibilita_regole v on v.funzione = r.funzione and v.dato = il_dato
         where r.persona_id = public.mia_persona() and r.ruolo = 'interno'
           and v.livello in ('tutto_lettura', 'tutto_modifica'));
$$;
revoke all on function public.puo_leggere_registro(text) from public, anon;
grant execute on function public.puo_leggere_registro(text) to authenticated;

create or replace function public.puo_scrivere_registro(il_dato text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select public.e_admin() or exists (
        select 1 from public.ruoli r
          join public.visibilita_regole v on v.funzione = r.funzione and v.dato = il_dato
         where r.persona_id = public.mia_persona() and r.ruolo = 'interno'
           and v.livello = 'tutto_modifica');
$$;
revoke all on function public.puo_scrivere_registro(text) from public, anon;
grant execute on function public.puo_scrivere_registro(text) to authenticated;

-- ═════════════════════════════════════════════════════════════════════════════
-- 2. REGISTRO DEGLI INTERVENTI
--    Dove, giorno e ora, reparto, operatore. Dentro ci finiscono anche i
--    guasti rilevati in automatico dalla sentinella e i blocchi generali.
-- ═════════════════════════════════════════════════════════════════════════════
create table if not exists public.registro_interventi (
    id          uuid primary key default gen_random_uuid(),
    reparto     text not null references public.blocchi_controllo (codice),
    tipo        text not null check (tipo in ('guasto_rilevato', 'intervento', 'ripristino', 'blocco_generale', 'backup', 'prova_ripristino')),
    descrizione text not null,
    -- Null = l'ha scritto il sistema (sentinella, verifica notturna).
    operatore_id   uuid references public.persone (id) on delete set null,
    operatore_nome text not null default 'sistema',
    il          timestamptz not null default now()
);
create index if not exists registro_interventi_idx on public.registro_interventi (il desc);
create index if not exists registro_interventi_reparto_idx on public.registro_interventi (reparto, il desc);
alter table public.registro_interventi enable row level security;
revoke all on public.registro_interventi from public, anon, authenticated;

-- Il tecnico o l'admin scrive un intervento a mano (guasto visto, riparazione,
-- blocco generale, backup fatto a mano, prova di ripristino mensile).
create or replace function public.registra_intervento(il_reparto text, il_tipo text, la_descrizione text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    io uuid := public.mia_persona();
    nuovo uuid;
begin
    if io is null or not public.puo_scrivere_registro('registro_interventi') then
        raise exception 'Il registro degli interventi lo scrive il reparto informatico' using errcode = '42501';
    end if;
    if il_reparto is null or not exists (select 1 from public.blocchi_controllo r where r.codice = il_reparto) then
        raise exception 'Reparto non previsto: %', il_reparto using errcode = '22023';
    end if;
    if il_tipo is null or il_tipo not in ('guasto_rilevato', 'intervento', 'ripristino', 'blocco_generale', 'backup', 'prova_ripristino') then
        raise exception 'Tipo di intervento non previsto: %', il_tipo using errcode = '22023';
    end if;
    if coalesce(length(trim(la_descrizione)), 0) < 5 then
        raise exception 'Serve la descrizione: cosa è successo e cosa è stato fatto' using errcode = '22023';
    end if;
    insert into public.registro_interventi (reparto, tipo, descrizione, operatore_id, operatore_nome)
    select il_reparto, il_tipo, trim(la_descrizione), io,
           coalesce(nullif(trim(coalesce(p.cognome, '') || ' ' || coalesce(p.nome, '')), ''), p.email, io::text)
      from public.persone p where p.id = io
    returning id into nuovo;
    return nuovo;
end;
$$;
revoke all on function public.registra_intervento(text, text, text) from public, anon;
grant execute on function public.registra_intervento(text, text, text) to authenticated;

-- Chi lo legge lo decide l'amministrazione (sezione 1b).
drop policy if exists registro_interventi_it on public.registro_interventi;
create policy registro_interventi_it on public.registro_interventi for select to authenticated
    using ((select public.puo_leggere_registro('registro_interventi')));
grant select on public.registro_interventi to authenticated;
drop policy if exists blocchi_controllo_it on public.blocchi_controllo;
create policy blocchi_controllo_it on public.blocchi_controllo for select to authenticated
    using ((select public.puo_leggere_registro('cruscotto_it')));
grant select on public.blocchi_controllo to authenticated;

-- ═════════════════════════════════════════════════════════════════════════════
-- 3. REGISTRO DEGLI ACCESSI
--    Entrata e uscita di ogni operatore, ogni giorno. Lo chiamano il pannello
--    e l'app al login e al logout.
-- ═════════════════════════════════════════════════════════════════════════════
create table if not exists public.registro_accessi (
    id          bigint generated always as identity primary key,
    persona_id  uuid references public.persone (id) on delete set null,
    persona_nome text not null,
    evento      text not null check (evento in ('entrata', 'uscita')),
    dettaglio   text,
    il          timestamptz not null default now()
);
-- Chi era al momento dell'accesso (i ruoli possono cambiare dopo).
-- Decisione del titolare: un gruppo per ogni categoria di persona, dai ruoli
-- dello schema: interni (admin e personale interno), proprietari, inquilini,
-- clienti_verifiche, agenzie, commerciali, avvocati. «altri» solo per chi non
-- ha nessun ruolo. Un ruolo che verrà aggiunto in futuro diventa da solo un
-- gruppo con il suo nome. Una persona può stare in più gruppi (es. proprietario
-- e inquilino): «gruppi» li tiene tutti.
--   ruoli    tutti i ruoli della persona; funzione = la funzione interna, se c'è
alter table public.registro_accessi drop column if exists gruppo;
alter table public.registro_accessi add column if not exists gruppi text[];
alter table public.registro_accessi add column if not exists ruoli text[];
alter table public.registro_accessi add column if not exists funzione text;
create index if not exists registro_accessi_idx on public.registro_accessi (il desc);
drop index if exists public.registro_accessi_gruppo_idx;
create index if not exists registro_accessi_gruppi_idx on public.registro_accessi using gin (gruppi);
create index if not exists registro_accessi_persona_idx on public.registro_accessi (persona_id, il desc);
alter table public.registro_accessi enable row level security;
revoke all on public.registro_accessi from public, anon, authenticated;

-- Il gruppo di un ruolo, e i gruppi di una persona dai suoi ruoli di adesso.
create or replace function public.gruppo_del_ruolo(il_ruolo text)
returns text
language sql
immutable
set search_path = ''
as $$
    select case il_ruolo
        when 'admin' then 'interni' when 'interno' then 'interni'
        when 'proprietario' then 'proprietari' when 'inquilino' then 'inquilini'
        when 'cliente' then 'clienti_verifiche' when 'agenzia' then 'agenzie'
        when 'commerciale' then 'commerciali' when 'avvocato' then 'avvocati'
        else il_ruolo
    end;
$$;
revoke all on function public.gruppo_del_ruolo(text) from public, anon, authenticated;

drop function if exists public.gruppo_accessi(uuid);
create or replace function public.gruppi_accessi(la_persona uuid)
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce((select array_agg(distinct public.gruppo_del_ruolo(r.ruolo::text) order by public.gruppo_del_ruolo(r.ruolo::text))
                       from public.ruoli r where r.persona_id = la_persona), array['altri']);
$$;
revoke all on function public.gruppi_accessi(uuid) from public, anon, authenticated;

create or replace function public.registra_accesso(l_evento text, il_dettaglio text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    io uuid := public.mia_persona();
begin
    if io is null then
        raise exception 'Serve l''accesso' using errcode = '42501';
    end if;
    if l_evento is null or l_evento not in ('entrata', 'uscita') then
        raise exception 'Evento non previsto: %', l_evento using errcode = '22023';
    end if;
    insert into public.registro_accessi (persona_id, persona_nome, evento, dettaglio, gruppi, ruoli, funzione)
    select io, coalesce(nullif(trim(coalesce(p.cognome, '') || ' ' || coalesce(p.nome, '')), ''), p.email, io::text),
           l_evento, nullif(trim(coalesce(il_dettaglio, '')), ''),
           public.gruppi_accessi(io),
           (select array_agg(r.ruolo::text order by r.ruolo) from public.ruoli r where r.persona_id = io),
           (select min(r.funzione) from public.ruoli r where r.persona_id = io and r.ruolo = 'interno')
      from public.persone p where p.id = io;
end;
$$;
revoke all on function public.registra_accesso(text, text) from public, anon;
grant execute on function public.registra_accesso(text, text) to authenticated;

-- Righe scritte prima che esistessero i gruppi: si completano con i ruoli di adesso.
update public.registro_accessi a
   set gruppi = public.gruppi_accessi(a.persona_id),
       ruoli = (select array_agg(r.ruolo::text order by r.ruolo) from public.ruoli r where r.persona_id = a.persona_id),
       funzione = (select min(r.funzione) from public.ruoli r where r.persona_id = a.persona_id and r.ruolo = 'interno')
 where a.gruppi is null and a.persona_id is not null;

-- La lettura con i filtri (pannello e app): giorno (ora italiana), gruppo
-- (interni, proprietari, inquilini, clienti_verifiche, agenzie, commerciali,
-- avvocati, altri), ruolo (proprietario, inquilino, agenzia, commerciale,
-- avvocato, admin, interno… oppure una funzione interna come istruttoria o it),
-- parte del nome. Le più recenti prima, al massimo «quanti».
create or replace function public.registro_accessi_leggi(il_giorno date default null, il_gruppo text default null,
                                                         il_ruolo text default null, il_nome text default null,
                                                         quanti integer default 500)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
    if not public.puo_leggere_registro('registro_accessi') then
        raise exception 'Il registro degli accessi non è tra quelli che puoi leggere' using errcode = '42501';
    end if;
    if il_gruppo is not null
       and il_gruppo not in ('interni', 'proprietari', 'inquilini', 'clienti_verifiche', 'agenzie', 'commerciali', 'avvocati', 'altri')
       and not exists (select 1 from public.ruoli r where public.gruppo_del_ruolo(r.ruolo::text) = il_gruppo) then
        raise exception 'Gruppo non previsto: %', il_gruppo using errcode = '22023';
    end if;
    return coalesce((
        select jsonb_agg(jsonb_build_object(
                   'id', a.id, 'personaId', a.persona_id, 'persona', a.persona_nome, 'evento', a.evento,
                   'dettaglio', a.dettaglio, 'gruppi', to_jsonb(a.gruppi), 'ruoli', to_jsonb(a.ruoli), 'funzione', a.funzione,
                   'il', a.il) order by a.il desc)
          from (select * from public.registro_accessi x
                 where (il_giorno is null or (x.il at time zone 'Europe/Rome')::date = il_giorno)
                   and (il_gruppo is null or il_gruppo = any (x.gruppi))
                   and (il_ruolo is null or il_ruolo = any (x.ruoli) or x.funzione = il_ruolo)
                   and (nullif(trim(coalesce(il_nome, '')), '') is null or x.persona_nome ilike '%' || trim(il_nome) || '%')
                 order by x.il desc
                 limit greatest(1, least(coalesce(quanti, 500), 2000))) a), '[]'::jsonb);
end;
$$;
revoke all on function public.registro_accessi_leggi(date, text, text, text, integer) from public, anon;
grant execute on function public.registro_accessi_leggi(date, text, text, text, integer) to authenticated;

drop policy if exists registro_accessi_it on public.registro_accessi;
create policy registro_accessi_it on public.registro_accessi for select to authenticated
    using ((select public.puo_leggere_registro('registro_accessi')));
grant select on public.registro_accessi to authenticated;

-- ═════════════════════════════════════════════════════════════════════════════
-- 4. STATO DEI REPARTI (il cruscotto) E AVVISI AL TECNICO
-- ═════════════════════════════════════════════════════════════════════════════
create table if not exists public.stato_blocchi (
    blocco         text primary key references public.blocchi_controllo (codice),
    stato          text not null check (stato in ('verde', 'giallo', 'rosso')),
    dettaglio      text,
    controllato_il timestamptz not null default now()
);
alter table public.stato_blocchi enable row level security;
revoke all on public.stato_blocchi from public, anon, authenticated;
drop policy if exists stato_blocchi_it on public.stato_blocchi;
create policy stato_blocchi_it on public.stato_blocchi for select to authenticated
    using ((select public.puo_leggere_registro('cruscotto_it')));
grant select on public.stato_blocchi to authenticated;

-- La storia: ogni cambio di colore resta scritto.
create table if not exists public.stato_blocchi_storia (
    id        bigint generated always as identity primary key,
    blocco    text not null references public.blocchi_controllo (codice),
    da_stato  text,
    a_stato   text not null,
    dettaglio text,
    il        timestamptz not null default now()
);
create index if not exists stato_blocchi_storia_idx on public.stato_blocchi_storia (blocco, il desc);
alter table public.stato_blocchi_storia enable row level security;
revoke all on public.stato_blocchi_storia from public, anon, authenticated;
drop policy if exists stato_blocchi_storia_it on public.stato_blocchi_storia;
create policy stato_blocchi_storia_it on public.stato_blocchi_storia for select to authenticated
    using ((select public.puo_leggere_registro('cruscotto_it')));
grant select on public.stato_blocchi_storia to authenticated;

-- Avvisa ogni tecnico (funzione 'it') su tutti i canali: email e SMS nella
-- coda (l'invio vero lo farà il fornitore, quando ci sarà), notifica in app.
-- Il canale «grafico» è il riquadro rosso del cruscotto.
create or replace function public.avvisa_tecnici(il_reparto text, il_titolo text, il_testo text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    tecnico record;
    quanti integer := 0;
begin
    for tecnico in
        select p.id, p.email, p.telefono
          from public.persone p
          join public.ruoli r on r.persona_id = p.id and r.ruolo = 'interno' and r.funzione = 'it'
    loop
        quanti := quanti + 1;
        if nullif(btrim(coalesce(tecnico.email, '')), '') is not null then
            insert into public.coda_invii (canale, destinatario_id, destinazione, tipo, oggetto, testo)
            values ('email', tecnico.id, btrim(tecnico.email), 'guasto_reparto', il_titolo, il_testo);
        end if;
        if nullif(btrim(coalesce(tecnico.telefono, '')), '') is not null then
            insert into public.coda_invii (canale, destinatario_id, destinazione, tipo, oggetto, testo)
            values ('sms', tecnico.id, btrim(tecnico.telefono), 'guasto_reparto', null, left(il_titolo || ' — ' || il_testo, 300));
        end if;
        insert into public.notifiche (destinatario_id, canale, tipo, titolo, testo, link)
        values (tecnico.id, 'in_app', 'guasto_reparto', il_titolo, il_testo, '/dashboard/admin/it');
    end loop;
    return quanti;
end;
$$;
revoke all on function public.avvisa_tecnici(text, text, text) from public, anon, authenticated;

-- La notifica in app si spegne quando chi la riceve la legge (pannello o app).
-- Solo le proprie: le altre non si toccano. Torna quante ne ha segnate.
create or replace function public.segna_notifiche_lette(le_notifiche uuid[] default null)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    io uuid := public.mia_persona();
    quante integer;
begin
    if io is null then
        raise exception 'Serve l''accesso' using errcode = '42501';
    end if;
    -- Senza elenco: tutte le proprie ancora da leggere.
    update public.notifiche set letta_il = now()
     where destinatario_id = io and letta_il is null
       and (le_notifiche is null or id = any (le_notifiche));
    get diagnostics quante = row_count;
    return quante;
end;
$$;
revoke all on function public.segna_notifiche_lette(uuid[]) from public, anon;
grant execute on function public.segna_notifiche_lette(uuid[]) to authenticated;

-- ─── I controlli di base della sentinella ────────────────────────────────────
-- Tornano NULL se va tutto bene, altrimenti il dettaglio del problema.
create or replace function public.sentinella_tabelle(le_tabelle text[])
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare t text;
begin
    foreach t in array le_tabelle loop
        if to_regclass('public.' || t) is null then
            return 'tabella mancante: ' || t;
        end if;
        begin
            execute format('select 1 from public.%I limit 1', t);
        exception when others then
            return 'tabella non leggibile: ' || t || ' (' || sqlerrm || ')';
        end;
    end loop;
    return null;
end;
$$;
revoke all on function public.sentinella_tabelle(text[]) from public, anon, authenticated;

create or replace function public.sentinella_funzioni(le_funzioni text[])
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare f text;
begin
    foreach f in array le_funzioni loop
        if to_regprocedure(f) is null then
            return 'funzione mancante: ' || f;
        end if;
    end loop;
    return null;
end;
$$;
revoke all on function public.sentinella_funzioni(text[]) from public, anon, authenticated;

-- I lavori programmati del blocco: devono esistere in cron.job e, dove il
-- database tiene lo storico (cron.job_run_details, c'è su Supabase vero),
-- l'ultimo giro non deve essere troppo vecchio né fallito.
create or replace function public.sentinella_cron(i_lavori text[], ore_massime integer)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    lavoro text;
    ultimo record;
begin
    foreach lavoro in array i_lavori loop
        if not exists (select 1 from cron.job j where j.jobname = lavoro) then
            return 'lavoro non programmato: ' || lavoro;
        end if;
        if to_regclass('cron.job_run_details') is not null then
            execute format(
                'select d.status, d.end_time from cron.job_run_details d join cron.job j on j.jobid = d.jobid
                  where j.jobname = %L order by d.start_time desc limit 1', lavoro)
            into ultimo;
            -- Mai partito: lo farà pg_cron al prossimo orario, non è un guasto.
            if ultimo.status is not null then
                if ultimo.status = 'failed' then
                    return 'ultimo giro fallito: ' || lavoro;
                end if;
                if ultimo.end_time is not null and ultimo.end_time < now() - make_interval(hours => ore_massime) then
                    return 'ultimo giro troppo vecchio: ' || lavoro || ' (' || to_char(ultimo.end_time, 'DD/MM HH24:MI') || ')';
                end if;
            end if;
        end if;
    end loop;
    return null;
end;
$$;
revoke all on function public.sentinella_cron(text[], integer) from public, anon, authenticated;

-- ─── La sentinella ───────────────────────────────────────────────────────────
-- Ogni 15 minuti prova ogni blocco con un autotest leggero e concreto.
-- Al passaggio a rosso: riga automatica nel registro degli interventi e
-- avvisi al tecnico su tutti i canali. Al ritorno a verde: riga di ripristino.
create or replace function public.sentinella_blocchi()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    r record;
    v_stato text;
    v_dett text;
    prima text;
    in_coda integer;
    coda_vecchia timestamptz;
    ultimo_backup record;
    verdi integer := 0; gialli integer := 0; rossi integer := 0;
begin
    for r in select codice, nome from public.blocchi_controllo order by ordine loop
        v_stato := 'verde';
        v_dett := null;
        begin
            case r.codice
                when 'anagrafiche' then
                    v_dett := coalesce(
                        public.sentinella_tabelle(array['persone', 'ruoli', 'posizioni']),
                        public.sentinella_funzioni(array['public.mia_persona()', 'public.e_interno()', 'public.aggiorna_persona(uuid, jsonb, text)']));
                when 'contratti' then
                    v_dett := public.sentinella_tabelle(array['contratti', 'immobili', 'titolarita']);
                when 'ciclo_mensile' then
                    v_dett := coalesce(
                        public.sentinella_tabelle(array['canoni_mese', 'segnalazioni', 'contestazioni']),
                        public.sentinella_funzioni(array['public.chiudi_mesi_non_rilevati(text)', 'public.chiudi_mese_morosita(text)']),
                        public.sentinella_cron(array['cria-chiusura-mese', 'cria-apertura-pratiche'], 32 * 24));
                when 'garanzia' then
                    v_dett := coalesce(
                        public.sentinella_tabelle(array['pratiche_morosita', 'indennizzi', 'piani_rientro']),
                        public.sentinella_funzioni(array['public.apri_pratiche_ritardo()']),
                        public.sentinella_cron(array['cria-pratiche-ritardo'], 26));
                when 'pagamenti' then
                    v_dett := coalesce(
                        public.sentinella_tabelle(array['movimenti_banca', 'bonifici_uscita']),
                        public.sentinella_funzioni(array['public.prepara_bonifici_canoni()']),
                        public.sentinella_cron(array['cria-bonifici-canoni'], 26));
                when 'documenti' then
                    v_dett := coalesce(
                        public.sentinella_tabelle(array['documenti']),
                        public.sentinella_funzioni(array['public.registra_documento(text, uuid, text, text, text, text, bigint, uuid, boolean, text)',
                                                          'public.cancella_documenti_scaduti()', 'public.verifica_documenti()']),
                        public.sentinella_cron(array['cria-cancella-documenti', 'cria-verifica-documenti'], 26),
                        case when not exists (select 1 from storage.buckets b where b.id = 'documenti')
                             then 'magazzino «documenti» mancante' end);
                when 'certificati' then
                    v_dett := coalesce(
                        public.sentinella_tabelle(array['certificati', 'richieste_verifica']),
                        public.sentinella_funzioni(array['public.certificato_dal_codice(text)']));
                when 'commerciale' then
                    v_dett := public.sentinella_tabelle(array['agenzie', 'vendite', 'provvigioni']);
                when 'comunicazioni' then
                    v_dett := public.sentinella_tabelle(array['notifiche', 'coda_invii', 'comunicazioni']);
                    -- Invio acceso ma lavoro che chiama la funzione sparito.
                    if v_dett is null and to_regclass('public.config_invio_coda') is not null
                       and exists (select 1 from public.config_invio_coda c where c.attiva)
                       and not exists (select 1 from cron.job j where j.jobname = 'cria-invia-coda') then
                        v_dett := 'invio email/SMS acceso ma il lavoro cria-invia-coda non è programmato';
                    end if;
                    if v_dett is null then
                        select count(*), min(creato_il) into in_coda, coda_vecchia
                          from public.coda_invii where stato = 'da_inviare';
                        if coda_vecchia is not null and coda_vecchia < now() - interval '24 hours' then
                            v_dett := 'coda invii ferma: il messaggio più vecchio aspetta da oltre 24 ore (' || in_coda || ' in coda)';
                        elsif coda_vecchia is not null and coda_vecchia < now() - interval '1 hour' then
                            v_stato := 'giallo';
                            v_dett := 'coda invii lenta: il messaggio più vecchio aspetta da oltre un''ora (' || in_coda || ' in coda)';
                        end if;
                    end if;
                when 'lavori_automatici' then
                    v_dett := public.sentinella_cron(array['cria-apertura-pratiche', 'cria-bonifici-canoni', 'cria-pratiche-ritardo',
                                                           'cria-chiusura-mese', 'cria-cancella-documenti', 'cria-sentinella',
                                                           'cria-verifica-documenti', 'cria-riepilogo-giornata'], 32 * 24);
                when 'backup' then
                    -- Il database deve esserci sempre (giallo finché non è mai partito).
                    -- File e riserva si controllano da quando hanno registrato la prima volta:
                    -- si accendono solo mettendo le variabili degli script.
                    select eseguito_il, esito, destinazione into ultimo_backup
                      from public.stato_backup where contenuto = 'database' and destinazione in ('cloud', 'pc')
                     order by eseguito_il desc limit 1;
                    if ultimo_backup.eseguito_il is null then
                        v_stato := 'giallo';
                        v_dett := 'nessun backup mai registrato: da attivare (server cloud e PC del reparto tecnico)';
                    elsif ultimo_backup.esito <> 'ok' then
                        v_dett := 'ultimo backup (' || ultimo_backup.destinazione || ') in errore, il ' || to_char(ultimo_backup.eseguito_il, 'DD/MM HH24:MI');
                    elsif ultimo_backup.eseguito_il < now() - interval '26 hours' then
                        v_dett := 'ultimo backup troppo vecchio: ' || to_char(ultimo_backup.eseguito_il, 'DD/MM/YYYY HH24:MI');
                    end if;
                    if v_dett is null then
                        select eseguito_il, esito, destinazione into ultimo_backup
                          from public.stato_backup where contenuto = 'file'
                         order by eseguito_il desc limit 1;
                        if ultimo_backup.eseguito_il is not null and ultimo_backup.esito <> 'ok' then
                            v_dett := 'ultima copia dei file (' || ultimo_backup.destinazione || ') in errore, il ' || to_char(ultimo_backup.eseguito_il, 'DD/MM HH24:MI');
                        elsif ultimo_backup.eseguito_il is not null and ultimo_backup.eseguito_il < now() - interval '26 hours' then
                            v_dett := 'ultima copia dei file troppo vecchia: ' || to_char(ultimo_backup.eseguito_il, 'DD/MM/YYYY HH24:MI');
                        end if;
                    end if;
                    if v_dett is null then
                        select eseguito_il, esito, destinazione into ultimo_backup
                          from public.stato_backup where destinazione = 'riserva'
                         order by eseguito_il desc limit 1;
                        if ultimo_backup.eseguito_il is not null and ultimo_backup.esito <> 'ok' then
                            v_dett := 'riversamento nella riserva in errore, il ' || to_char(ultimo_backup.eseguito_il, 'DD/MM HH24:MI');
                        elsif ultimo_backup.eseguito_il is not null and ultimo_backup.eseguito_il < now() - interval '26 hours' then
                            v_dett := 'riversamento nella riserva troppo vecchio: ' || to_char(ultimo_backup.eseguito_il, 'DD/MM/YYYY HH24:MI');
                        end if;
                    end if;
                else
                    v_stato := 'giallo';
                    v_dett := 'nessun controllo previsto per questo blocco';
            end case;
        exception when others then
            v_stato := 'rosso';
            v_dett := 'controllo fallito: ' || sqlerrm;
        end;
        if v_dett is not null and v_stato = 'verde' then
            v_stato := 'rosso';
        end if;

        select s.stato into prima from public.stato_blocchi s where s.blocco = r.codice;
        insert into public.stato_blocchi (blocco, stato, dettaglio, controllato_il)
        values (r.codice, v_stato, v_dett, now())
        on conflict (blocco) do update set stato = excluded.stato, dettaglio = excluded.dettaglio, controllato_il = excluded.controllato_il;

        if prima is distinct from v_stato then
            insert into public.stato_blocchi_storia (blocco, da_stato, a_stato, dettaglio) values (r.codice, prima, v_stato, v_dett);
        end if;
        -- Va rosso: riga nel registro e avvisi su tutti i canali.
        if v_stato = 'rosso' and (prima is null or prima <> 'rosso') then
            insert into public.registro_interventi (reparto, tipo, descrizione, operatore_nome)
            values (r.codice, 'guasto_rilevato', 'Guasto rilevato dalla sentinella — ' || r.nome || ': ' || coalesce(v_dett, 'senza dettaglio'), 'sistema');
            perform public.avvisa_tecnici(r.codice,
                'CRIA: guasto nel blocco «' || r.nome || '»',
                'La sentinella ha trovato un problema nel blocco «' || r.nome || '»: ' || coalesce(v_dett, 'senza dettaglio') || '. Apri il cruscotto IT per i dettagli.');
        end if;
        -- Torna verde dopo un rosso: resta scritto anche questo.
        if v_stato = 'verde' and prima = 'rosso' then
            insert into public.registro_interventi (reparto, tipo, descrizione, operatore_nome)
            values (r.codice, 'ripristino', 'Il blocco «' || r.nome || '» è tornato verde al controllo della sentinella.', 'sistema');
        end if;

        if v_stato = 'verde' then verdi := verdi + 1;
        elsif v_stato = 'giallo' then gialli := gialli + 1;
        else rossi := rossi + 1; end if;
    end loop;
    return jsonb_build_object('ok', true, 'verdi', verdi, 'gialli', gialli, 'rossi', rossi, 'controllatoIl', now());
end;
$$;
revoke all on function public.sentinella_blocchi() from public, anon, authenticated;
grant execute on function public.sentinella_blocchi() to service_role;

-- Ogni 15 minuti.
select cron.schedule('cria-sentinella', '*/15 * * * *', $job$select public.sentinella_blocchi()$job$);

-- ═════════════════════════════════════════════════════════════════════════════
-- 5. STATO DEI BACKUP
--    Gli script di ops/ (backup-cloud.sh, backup-pc.sh) registrano qui ogni
--    copia: quando, dove, quanto pesa, com'è andata.
-- ═════════════════════════════════════════════════════════════════════════════
create table if not exists public.stato_backup (
    id              uuid primary key default gen_random_uuid(),
    eseguito_il     timestamptz not null default now(),
    destinazione    text not null check (destinazione in ('cloud', 'pc')),
    archivio        text,
    dimensione_byte bigint check (dimensione_byte is null or dimensione_byte >= 0),
    esito           text not null check (esito in ('ok', 'errore')),
    note            text
);
-- Cosa è stato copiato: il database o i file dei documenti (PDF, foto). La
-- destinazione «riserva» è il riversamento notturno nel progetto di riserva.
alter table public.stato_backup add column if not exists contenuto text not null default 'database';
do $$
declare n text;
begin
    for n in
        select c.conname from pg_constraint c
         where c.conrelid = 'public.stato_backup'::regclass and c.contype = 'c'
           and (pg_get_constraintdef(c.oid) ilike '%destinazione%' or pg_get_constraintdef(c.oid) ilike '%contenuto%')
    loop
        execute format('alter table public.stato_backup drop constraint %I', n);
    end loop;
    alter table public.stato_backup add constraint stato_backup_destinazione_check check (destinazione in ('cloud', 'pc', 'riserva'));
    alter table public.stato_backup add constraint stato_backup_contenuto_check check (contenuto in ('database', 'file'));
end $$;
create index if not exists stato_backup_idx on public.stato_backup (eseguito_il desc);
create index if not exists stato_backup_tipo_idx on public.stato_backup (contenuto, destinazione, eseguito_il desc);
alter table public.stato_backup enable row level security;
revoke all on public.stato_backup from public, anon, authenticated;
drop policy if exists stato_backup_it on public.stato_backup;
create policy stato_backup_it on public.stato_backup for select to authenticated
    using ((select public.puo_leggere_registro('cruscotto_it')));
grant select on public.stato_backup to authenticated;

-- Un parametro in più (il contenuto): la versione vecchia si toglie.
drop function if exists public.registra_backup(text, text, bigint, text, text);
create or replace function public.registra_backup(la_destinazione text, l_esito text, la_dimensione bigint default null,
                                                  l_archivio text default null, le_note text default null,
                                                  il_contenuto text default 'database')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare nuovo uuid;
begin
    insert into public.stato_backup (destinazione, esito, dimensione_byte, archivio, note, contenuto)
    values (la_destinazione, l_esito, la_dimensione, l_archivio, nullif(trim(coalesce(le_note, '')), ''),
            coalesce(il_contenuto, 'database'))
    returning id into nuovo;
    return nuovo;
end;
$$;
revoke all on function public.registra_backup(text, text, bigint, text, text, text) from public, anon, authenticated;
grant execute on function public.registra_backup(text, text, bigint, text, text, text) to service_role;

-- ═════════════════════════════════════════════════════════════════════════════
-- 6. REGISTRO DELLE OPERAZIONI
--    Tutte le scritture di tutti gli operatori (creazioni, modifiche,
--    cancellazioni) su tutte le tabelle di dati. Per le modifiche restano
--    solo le colonne cambiate, in jsonb compatto: { colonna: [prima, dopo] }.
-- ═════════════════════════════════════════════════════════════════════════════
create table if not exists public.registro_operazioni (
    id           bigint generated always as identity primary key,
    tabella      text not null,
    operazione   text not null check (operazione in ('INSERT', 'UPDATE', 'DELETE')),
    chiave       text,
    operatore_id uuid,
    operatore    text not null default 'sistema',
    colonne      jsonb,
    il           timestamptz not null default now()
);
create index if not exists registro_operazioni_idx on public.registro_operazioni (il desc);
create index if not exists registro_operazioni_tabella_idx on public.registro_operazioni (tabella, il desc);
create index if not exists registro_operazioni_operatore_idx on public.registro_operazioni (operatore_id, il desc);
alter table public.registro_operazioni enable row level security;
revoke all on public.registro_operazioni from public, anon, authenticated;
drop policy if exists registro_operazioni_it on public.registro_operazioni;
create policy registro_operazioni_it on public.registro_operazioni for select to authenticated
    using ((select public.puo_leggere_registro('registro_operazioni')));
grant select on public.registro_operazioni to authenticated;

create or replace function public.registro_operazioni_tg()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    io uuid;
    chi text := 'sistema';
    vecchio jsonb;
    nuovo jsonb;
    la_chiave text;
    cambi jsonb;
begin
    io := public.mia_persona();
    if io is not null then
        select coalesce(nullif(trim(coalesce(p.cognome, '') || ' ' || coalesce(p.nome, '')), ''), p.email, io::text)
          into chi from public.persone p where p.id = io;
        chi := coalesce(chi, io::text);
    end if;
    if tg_op <> 'INSERT' then vecchio := to_jsonb(old); end if;
    if tg_op <> 'DELETE' then nuovo := to_jsonb(new); end if;
    -- La chiave della riga: le colonne della chiave primaria, passate quando
    -- il trigger è stato attaccato.
    if tg_nargs > 0 and coalesce(tg_argv[0], '') <> '' then
        select string_agg(coalesce(coalesce(nuovo, vecchio) ->> k, '?'), '/')
          into la_chiave
          from unnest(string_to_array(tg_argv[0], ',')) k;
    end if;
    if tg_op = 'UPDATE' then
        select jsonb_object_agg(k, jsonb_build_array(vecchio -> k, nuovo -> k))
          into cambi
          from (select jsonb_object_keys(nuovo) k) t
         where (nuovo -> k) is distinct from (vecchio -> k);
        -- Niente è cambiato davvero: non si scrive.
        if cambi is null then
            return null;
        end if;
    end if;
    insert into public.registro_operazioni (tabella, operazione, chiave, operatore_id, operatore, colonne)
    values (tg_table_name, tg_op, la_chiave, io, chi, cambi);
    return null;
end;
$$;
revoke all on function public.registro_operazioni_tg() from public, anon, authenticated;

-- Attacca il trigger a tutte le tabelle di dati di public, ESCLUSI i registri
-- stessi e le code (per non auto-alimentarsi), la configurazione dell'invio
-- (contiene un segreto) e le tabelle che sono già un
-- registro (audit_log, accessi_log, persone_modifiche, storici, tentativi).
-- Rieseguibile: il trigger si rifà uguale. Una tabella creata in un file
-- futuro va aggiunta rieseguendo questo blocco (sta in fondo allo schema).
do $$
declare
    t record;
    pk text;
begin
    for t in
        select c.oid, c.relname
          from pg_class c
          join pg_namespace n on n.oid = c.relnamespace
         where n.nspname = 'public' and c.relkind = 'r'
           and c.relname not in (
                'registro_operazioni', 'registro_accessi', 'registro_interventi',
                'stato_blocchi', 'stato_blocchi_storia', 'stato_backup', 'riepilogo_giornata',
                'coda_invii', 'otp_piano', 'notifiche', 'comunicazioni', 'config_invio_coda', 'file_cancellati',
                -- public.reparti (reparti aziendali del database vero, non nei file del repo): non si tocca.
                'reparti',
                'audit_log', 'accessi_log', 'persone_modifiche',
                'verifiche_certificato_tentativi', 'testi_sito_storico')
         order by c.relname
    loop
        select string_agg(a.attname, ',' order by s)
          into pk
          from pg_index i
          cross join lateral generate_subscripts(i.indkey, 1) s
          join pg_attribute a on a.attrelid = i.indrelid and a.attnum = i.indkey[s]
         where i.indrelid = t.oid and i.indisprimary;
        execute format('drop trigger if exists registro_operazioni_t on public.%I', t.relname);
        execute format('create trigger registro_operazioni_t after insert or update or delete on public.%I for each row execute function public.registro_operazioni_tg(%L)',
                       t.relname, coalesce(pk, ''));
    end loop;
end $$;

-- ═════════════════════════════════════════════════════════════════════════════
-- 7. NOMI PARLANTI DEI DOCUMENTI E IMPRONTA
--    Cartella per cliente (la sua cartella nel magazzino), file
--    cognome_nome_tipodocumento_mese_ggmmaa (es. rossi_mario_ricevuta_dicembre_051226),
--    minuscolo, senza accenti né spazi; _HHMM solo se due file collidono.
--    Serve a ricostruire a mano un giorno perso. Nessuna rinomina dei file
--    già salvati: la regola vale per i file nuovi.
-- ═════════════════════════════════════════════════════════════════════════════
alter table public.documenti add column if not exists impronta text;

-- Da un testo qualsiasi a un pezzo di nome file: minuscolo, senza accenti,
-- solo lettere, numeri e trattino basso.
create or replace function public.slug_nome(il_testo text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
    select btrim(regexp_replace(lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(il_testo, ''))), '[^a-z0-9]+', '_', 'g'), '_');
$$;
revoke all on function public.slug_nome(text) from public, anon, authenticated;

-- Il nome del file: cognome_nome_tipodocumento_mese_ggmmaa(.estensione).
-- Per le società senza cognome si usa la ragione sociale.
create or replace function public.nome_documento(la_persona uuid, il_tipo text, il_momento timestamptz default now(), l_estensione text default null)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    p public.persone;
    qui timestamptz := coalesce(il_momento, now());
    mesi constant text[] := array['gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno',
                                  'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre'];
    locale timestamp := qui at time zone 'Europe/Rome';
    parti text[] := '{}';
begin
    select * into p from public.persone where id = la_persona;
    parti := array_append(parti, coalesce(nullif(public.slug_nome(p.cognome), ''), nullif(public.slug_nome(p.ragione_sociale), ''), 'cliente'));
    if nullif(public.slug_nome(p.nome), '') is not null then
        parti := array_append(parti, public.slug_nome(p.nome));
    end if;
    parti := array_append(parti, coalesce(nullif(public.slug_nome(il_tipo), ''), 'documento'));
    parti := array_append(parti, mesi[extract(month from locale)::int]);
    parti := array_append(parti, to_char(locale, 'DDMMYY'));
    return array_to_string(parti, '_') || case when nullif(public.slug_nome(l_estensione), '') is not null
                                               then '.' || public.slug_nome(l_estensione) else '' end;
end;
$$;
revoke all on function public.nome_documento(uuid, text, timestamptz, text) from public, anon, authenticated;

-- Il percorso nel magazzino: <cartella del cliente>/<nome parlante>.
-- Se il nome è già preso, si aggiunge _HHMM (e, se serve ancora, _HHMMSS).
-- `ignora` serve a non contare come collisione il file appena caricato.
create or replace function public.percorso_documento_libero(la_persona uuid, il_tipo text, l_estensione text default null, ignora text default null)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    base text := public.nome_documento(la_persona, il_tipo, now(), null);
    ext text := case when nullif(public.slug_nome(l_estensione), '') is not null then '.' || public.slug_nome(l_estensione) else '' end;
    cartella text := la_persona::text || '/';
    locale timestamp := now() at time zone 'Europe/Rome';
    tentativo text;
    suffisso text;
begin
    foreach suffisso in array array['', '_' || to_char(locale, 'HH24MI'), '_' || to_char(locale, 'HH24MISS')] loop
        tentativo := cartella || base || suffisso || ext;
        if tentativo = ignora then
            return tentativo;
        end if;
        if not exists (select 1 from public.documenti d where d.percorso = tentativo and d.cancellato_il is null)
           and not exists (select 1 from storage.objects o where o.bucket_id = 'documenti' and o.name = tentativo
                            and (ignora is null or o.name <> ignora)) then
            return tentativo;
        end if;
    end loop;
    -- Due file uguali nello stesso secondo: ci si arrende all'id.
    return cartella || base || '_' || left(gen_random_uuid()::text, 8) || ext;
end;
$$;
revoke all on function public.percorso_documento_libero(uuid, text, text, text) from public, anon, authenticated;

-- Il pannello e l'app chiedono QUI il percorso prima di caricare il file:
-- così il file nasce già con il nome giusto.
create or replace function public.percorso_documento(il_tipo text, il_nome_file text default null, la_persona uuid default null)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    io uuid := public.mia_persona();
    di_chi uuid := coalesce(la_persona, io);
    ext text := nullif(public.slug_nome((regexp_match(coalesce(il_nome_file, ''), '\.([A-Za-z0-9]{1,6})\s*$'))[1]), '');
begin
    if io is null then
        raise exception 'Serve l''accesso' using errcode = '42501';
    end if;
    if di_chi is distinct from io and not public.e_interno() then
        raise exception 'Il documento si carica a proprio nome' using errcode = '42501';
    end if;
    if not exists (select 1 from public.persone p where p.id = di_chi) then
        raise exception 'Persona non trovata' using errcode = 'P0002';
    end if;
    return public.percorso_documento_libero(di_chi, il_tipo, ext, null);
end;
$$;
revoke all on function public.percorso_documento(text, text, uuid) from public, anon;
grant execute on function public.percorso_documento(text, text, uuid) to authenticated;

-- registra_documento: come in 82 (stesse regole su chi può), più l'impronta
-- (hash SHA-256) calcolata da chi carica. Il nome parlante si chiede prima
-- con percorso_documento(); i file già salvati non si rinominano.
-- La firma cambia (un parametro in più): la vecchia si toglie per non avere
-- due versioni in giro.
drop function if exists public.registra_documento(text, uuid, text, text, text, text, bigint, uuid, boolean);
create or replace function public.registra_documento(
    l_entita text, l_id uuid, il_tipo text, il_nome text, il_percorso text,
    il_mime text default null, la_dimensione bigint default null,
    la_persona uuid default null, sensibile boolean default false,
    l_impronta text default null
)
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
    -- Il percorso resta quello del file caricato: il nome parlante lo dà
    -- percorso_documento() PRIMA del caricamento. Qui non si rinomina niente
    -- (su Supabase cambiare la riga di storage.objects non sposta il file).
    insert into public.documenti (persona_id, entita_tipo, entita_id, tipo, nome_file, percorso, mime, dimensione,
                                  stato, caricato_da, sensibile, impronta)
    values (di_chi, l_entita, l_id, il_tipo, il_nome, il_percorso, il_mime, la_dimensione,
            'in_attesa', public.mia_persona(), sensibile, nullif(btrim(coalesce(l_impronta, '')), ''))
    returning id into nuovo;
    return nuovo;
end;
$$;
revoke all on function public.registra_documento(text, uuid, text, text, text, text, bigint, uuid, boolean, text) from public, anon;
grant execute on function public.registra_documento(text, uuid, text, text, text, text, bigint, uuid, boolean, text) to authenticated;

-- ─── La verifica notturna: nessun file deve sparire ──────────────────────────
-- Confronta i documenti vivi con il magazzino: un documento con un percorso
-- ma senza file è un guasto (registro + avvisi al tecnico).
create or replace function public.verifica_documenti()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    mancanti integer := 0;
    esempi text;
begin
    -- I percorsi dei file cancellati servono alle copie per 40 giorni, non oltre.
    delete from public.file_cancellati where il < now() - interval '40 days';
    select string_agg(d.percorso, ', ' order by d.caricato_il desc)
      into esempi
      from (select d2.percorso, d2.caricato_il
              from public.documenti d2
             where d2.cancellato_il is null and d2.percorso is not null
               and not exists (select 1 from storage.objects o where o.bucket_id = 'documenti' and o.name = d2.percorso)
             order by d2.caricato_il desc
             limit 5) d;
    select count(*) into mancanti
      from public.documenti d2
     where d2.cancellato_il is null and d2.percorso is not null
       and not exists (select 1 from storage.objects o where o.bucket_id = 'documenti' and o.name = d2.percorso);
    if mancanti > 0 then
        insert into public.registro_interventi (reparto, tipo, descrizione, operatore_nome)
        values ('documenti', 'guasto_rilevato',
                'Verifica notturna: ' || mancanti || ' file sparit' || case when mancanti = 1 then 'o' else 'i' end ||
                ' dal magazzino (es. ' || coalesce(esempi, '—') || ')', 'sistema');
        perform public.avvisa_tecnici('documenti',
            'CRIA: ' || mancanti || ' file sparit' || case when mancanti = 1 then 'o' else 'i' end || ' dal magazzino',
            'La verifica notturna ha trovato ' || mancanti || ' document' || case when mancanti = 1 then 'o' else 'i' end ||
            ' con il percorso scritto ma senza il file nel magazzino. Esempi: ' || coalesce(esempi, '—'));
    end if;
    return mancanti;
end;
$$;
revoke all on function public.verifica_documenti() from public, anon, authenticated;
grant execute on function public.verifica_documenti() to service_role;

-- ─── Documenti cancellati: per privacy via subito dalle copie dei file ──────
-- Decisione del titolare: SOLO le cancellazioni per privacy spariscono subito
-- da tutte le copie dei file (copia e storico, cloud e PC). Sono privacy:
--   • la conservazione scaduta (cancellare_il raggiunto: candidato rifiutato a
--     +30 giorni, termini di legge) → cancella_documenti_scaduti();
--   • il diritto all'oblio e le richieste del DPO → cancella_documento_privacy(),
--     che possono usare il DPO e l'admin.
-- Un documento cancellato a mano da un dipendente (cancella_documento) è
-- «manuale»: il file resta recuperabile nello storico delle copie per 30 giorni,
-- come ogni normale sostituzione o sparizione.
-- Ogni cancellazione lascia qui il percorso e il tipo. Il percorso contiene il
-- nome del cliente: la riga si tiene 40 giorni, poi verifica_documenti() la toglie.
create table if not exists public.file_cancellati (
    id            bigint generated always as identity primary key,
    documento_id  uuid,
    percorso      text not null,
    motivo        text,
    il            timestamptz not null default now()
);
alter table public.file_cancellati add column if not exists tipo text not null default 'manuale';
do $$
begin
    if not exists (select 1 from pg_constraint where conname = 'file_cancellati_tipo_check') then
        alter table public.file_cancellati add constraint file_cancellati_tipo_check check (tipo in ('privacy', 'manuale'));
    end if;
end $$;
create index if not exists file_cancellati_il_idx on public.file_cancellati (il desc);
alter table public.file_cancellati enable row level security;
revoke all on public.file_cancellati from public, anon, authenticated;

-- Privacy se: lo dice la funzione che sta cancellando (cria.cancellazione_privacy,
-- valida solo dentro quella transazione) oppure la conservazione è scaduta.
create or replace function public.ricorda_file_cancellato_tg()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare il_tipo text;
begin
    if tg_op = 'DELETE' then
        if old.percorso is not null then
            insert into public.file_cancellati (documento_id, percorso, motivo, tipo)
            values (old.id, old.percorso, 'riga del documento eliminata',
                    case when coalesce(current_setting('cria.cancellazione_privacy', true), '') = 'on' then 'privacy' else 'manuale' end);
        end if;
        return null;
    end if;
    if old.percorso is not null and new.percorso is null and new.cancellato_il is not null then
        il_tipo := case
            when coalesce(current_setting('cria.cancellazione_privacy', true), '') = 'on' then 'privacy'
            when new.cancellare_il is not null and new.cancellare_il <= current_date then 'privacy'
            else 'manuale'
        end;
        insert into public.file_cancellati (documento_id, percorso, motivo, tipo) values (new.id, old.percorso, new.motivo, il_tipo);
    end if;
    return null;
end;
$$;
revoke all on function public.ricorda_file_cancellato_tg() from public, anon, authenticated;
drop trigger if exists ricorda_file_cancellato on public.documenti;
create trigger ricorda_file_cancellato after update of percorso or delete on public.documenti
    for each row execute function public.ricorda_file_cancellato_tg();

-- Cancellazione per privacy (diritto all'oblio, richiesta del DPO): il DPO o
-- l'admin, con il motivo. Il file sparisce dal magazzino e, la notte dopo, da
-- tutte le copie.
create or replace function public.cancella_documento_privacy(il_documento uuid, il_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare d public.documenti;
begin
    if not (public.e_admin() or public.ha_funzione('dpo')) then
        raise exception 'La cancellazione per privacy la decidono il DPO o l''admin' using errcode = '42501';
    end if;
    if coalesce(length(trim(il_motivo)), 0) < 5 then
        raise exception 'Serve il motivo (es. diritto all''oblio, richiesta del DPO)' using errcode = '22023';
    end if;
    select * into d from public.documenti where id = il_documento and cancellato_il is null for update;
    if not found then
        raise exception 'Documento non trovato' using errcode = 'P0002';
    end if;
    perform set_config('cria.cancellazione_privacy', 'on', true);
    if d.percorso is not null then
        delete from storage.objects where bucket_id = 'documenti' and name = d.percorso;
    end if;
    update public.documenti set cancellato_il = now(), percorso = null, motivo = 'Privacy: ' || trim(il_motivo)
     where id = il_documento;
    perform set_config('cria.cancellazione_privacy', '', true);
end;
$$;
revoke all on function public.cancella_documento_privacy(uuid, text) from public, anon;
grant execute on function public.cancella_documento_privacy(uuid, text) to authenticated;

-- Di notte, sfalsata rispetto agli altri lavori (02:20 UTC; la cancellazione
-- dei documenti scaduti è alle 03:00).
select cron.schedule('cria-verifica-documenti', '20 2 * * *', $job$select public.verifica_documenti()$job$);

-- ═════════════════════════════════════════════════════════════════════════════
-- 8. RIEPILOGO DI CHIUSURA GIORNATA
--    I conteggi del giorno, per ricostruire a mano un giorno perso insieme
--    ai nomi parlanti dei file.
-- ═════════════════════════════════════════════════════════════════════════════
create table if not exists public.riepilogo_giornata (
    giorno              date primary key,
    nuove_persone       integer not null default 0,
    nuovi_contratti     integer not null default 0,
    segnalazioni        integer not null default 0,
    pratiche_aperte     integer not null default 0,
    pratiche_chiuse     integer not null default 0,
    morosita_aperte     integer not null default 0,
    morosita_chiuse     integer not null default 0,
    movimenti           integer not null default 0,
    documenti_caricati  integer not null default 0,
    certificati_emessi  integer not null default 0,
    creato_il           timestamptz not null default now()
);
alter table public.riepilogo_giornata enable row level security;
revoke all on public.riepilogo_giornata from public, anon, authenticated;
drop policy if exists riepilogo_giornata_it on public.riepilogo_giornata;
create policy riepilogo_giornata_it on public.riepilogo_giornata for select to authenticated
    using ((select public.puo_leggere_registro('cruscotto_it')));
grant select on public.riepilogo_giornata to authenticated;

-- Senza parametro riepiloga IERI (ora italiana): il cron gira appena dopo la
-- mezzanotte italiana e chiude la giornata appena finita.
create or replace function public.riepiloga_giornata(il_giorno date default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    g date := coalesce(il_giorno, ((now() at time zone 'Europe/Rome')::date - 1));
    r public.riepilogo_giornata;
begin
    insert into public.riepilogo_giornata as rg
        (giorno, nuove_persone, nuovi_contratti, segnalazioni, pratiche_aperte, pratiche_chiuse,
         morosita_aperte, morosita_chiuse, movimenti, documenti_caricati, certificati_emessi, creato_il)
    values (g,
        (select count(*) from public.persone p where (p.creata_il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.contratti c where (c.creato_il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.segnalazioni s where (s.il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.pratiche p where (p.aperta_il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.pratiche p where (p.conclusa_il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.pratiche_morosita m where (m.aperta_il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.pratiche_morosita m where (m.chiusa_il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.movimenti_banca mb where (mb.caricato_il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.documenti d where (d.caricato_il at time zone 'Europe/Rome')::date = g),
        (select count(*) from public.certificati c where (c.emesso_il at time zone 'Europe/Rome')::date = g),
        now())
    on conflict (giorno) do update set
        nuove_persone = excluded.nuove_persone, nuovi_contratti = excluded.nuovi_contratti,
        segnalazioni = excluded.segnalazioni, pratiche_aperte = excluded.pratiche_aperte,
        pratiche_chiuse = excluded.pratiche_chiuse, morosita_aperte = excluded.morosita_aperte,
        morosita_chiuse = excluded.morosita_chiuse, movimenti = excluded.movimenti,
        documenti_caricati = excluded.documenti_caricati, certificati_emessi = excluded.certificati_emessi,
        creato_il = now()
    returning * into r;
    return to_jsonb(r);
end;
$$;
revoke all on function public.riepiloga_giornata(date) from public, anon, authenticated;
grant execute on function public.riepiloga_giornata(date) to service_role;

-- Appena dopo la mezzanotte italiana (23:05 UTC = 00:05 in inverno, 01:05 in
-- estate): in entrambi i casi la giornata italiana è appena finita.
select cron.schedule('cria-riepilogo-giornata', '5 23 * * *', $job$select public.riepiloga_giornata()$job$);

-- ═════════════════════════════════════════════════════════════════════════════
-- 9. L'INVIO DELLA CODA (email e SMS)
--    Il fornitore si collega dopo. Intanto è tutto pronto:
--    • la funzione Edge supabase/functions/invia-coda prende i messaggi con
--      prendi_coda_invii(), li spedisce con l'adattatore configurato e scrive
--      l'esito con esito_invio();
--    • il testo dei codici OTP si cancella appena il messaggio è inviato (o
--      definitivamente fallito, o scaduto prima dell'invio);
--    • il lavoro «cria-invia-coda» (ogni minuto) NON esiste finché qualcuno non
--      chiama attiva_invio_coda(indirizzo della funzione, segreto). Si spegne
--      con disattiva_invio_coda(). Indirizzo e segreto stanno solo nel database
--      (tabella senza accesso per gli utenti), mai nei file.
-- ═════════════════════════════════════════════════════════════════════════════
do $$
declare n text;
begin
    for n in
        select c.conname from pg_constraint c
         where c.conrelid = 'public.coda_invii'::regclass and c.contype = 'c'
           and pg_get_constraintdef(c.oid) ilike '%stato%'
    loop
        execute format('alter table public.coda_invii drop constraint %I', n);
    end loop;
    alter table public.coda_invii add constraint coda_invii_stato_check
        check (stato in ('da_inviare', 'in_invio', 'inviato', 'errore'));
end $$;
alter table public.coda_invii add column if not exists id_fornitore text;
alter table public.coda_invii add column if not exists preso_il timestamptz;

-- Il testo che resta al posto del codice, dopo l'invio.
create or replace function public.testo_senza_codice(il_tipo text, il_testo text)
returns text
language sql
immutable
set search_path = ''
as $$
    select case when il_tipo like 'otp%' then 'Codice rimosso dopo l''invio' else il_testo end;
$$;
revoke all on function public.testo_senza_codice(text, text) from public, anon, authenticated;

-- La funzione Edge prende fino a «quanti» messaggi dei canali che sa spedire.
-- Un messaggio preso e mai chiuso (funzione caduta) torna in coda dopo 10 minuti.
-- Un messaggio scaduto prima dell'invio (es. un codice OTP vecchio) non parte.
create or replace function public.prendi_coda_invii(quanti integer default 20, i_canali text[] default array['email', 'sms'])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare presi jsonb;
begin
    update public.coda_invii set stato = 'da_inviare', preso_il = null
     where stato = 'in_invio' and preso_il < now() - interval '10 minutes';
    update public.coda_invii
       set stato = 'errore', errore = 'Scaduto prima dell''invio', testo = public.testo_senza_codice(tipo, testo)
     where stato = 'da_inviare' and scade_il is not null and scade_il < now();
    with scelti as (
        select c.id from public.coda_invii c
         where c.stato = 'da_inviare' and c.canale::text = any (i_canali)
         order by c.creato_il
         limit greatest(1, least(coalesce(quanti, 20), 200))
         for update skip locked
    ), presi_ora as (
        update public.coda_invii c
           set stato = 'in_invio', preso_il = now(), tentativi = c.tentativi + 1
          from scelti where c.id = scelti.id
        returning c.id, c.canale, c.destinazione, c.tipo, c.oggetto, c.testo, c.tentativi
    )
    select coalesce(jsonb_agg(jsonb_build_object('id', id, 'canale', canale, 'destinazione', destinazione, 'tipo', tipo,
                                                 'oggetto', oggetto, 'testo', testo, 'tentativi', tentativi)), '[]'::jsonb)
      into presi from presi_ora;
    return presi;
end;
$$;
revoke all on function public.prendi_coda_invii(integer, text[]) from public, anon, authenticated;
grant execute on function public.prendi_coda_invii(integer, text[]) to service_role;

-- L'esito di un messaggio. Riuscito: «inviato». Fallito: torna in coda, e dopo
-- 5 tentativi resta «errore». Nei due casi finali il codice OTP si cancella.
create or replace function public.esito_invio(il_messaggio uuid, riuscito boolean, l_errore text default null, l_id_fornitore text default null)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    m public.coda_invii;
    nuovo text;
begin
    select * into m from public.coda_invii where id = il_messaggio for update;
    if not found then
        raise exception 'Messaggio non trovato' using errcode = 'P0002';
    end if;
    if m.stato <> 'in_invio' then
        return m.stato;   -- già chiuso: non si tocca
    end if;
    nuovo := case when riuscito then 'inviato' when m.tentativi >= 5 then 'errore' else 'da_inviare' end;
    update public.coda_invii
       set stato = nuovo,
           inviato_il = case when riuscito then now() else inviato_il end,
           errore = case when riuscito then null else left(coalesce(l_errore, 'errore sconosciuto'), 500) end,
           id_fornitore = coalesce(l_id_fornitore, id_fornitore),
           preso_il = null,
           testo = case when nuovo in ('inviato', 'errore') then public.testo_senza_codice(tipo, testo) else testo end
     where id = il_messaggio;
    return nuovo;
end;
$$;
revoke all on function public.esito_invio(uuid, boolean, text, text) from public, anon, authenticated;
grant execute on function public.esito_invio(uuid, boolean, text, text) to service_role;

-- La configurazione del lavoro che chiama la funzione: una riga sola.
create table if not exists public.config_invio_coda (
    id          boolean primary key default true check (id),
    url         text not null,
    segreto     text not null,
    attiva      boolean not null default true,
    aggiornata_il timestamptz not null default now()
);
alter table public.config_invio_coda enable row level security;
revoke all on public.config_invio_coda from public, anon, authenticated;

create or replace function public.chiama_invia_coda()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare cfg public.config_invio_coda;
begin
    select * into cfg from public.config_invio_coda where id;
    if not found or not cfg.attiva then
        return 'spento';
    end if;
    if not exists (select 1 from public.coda_invii where stato = 'da_inviare') then
        return 'niente da inviare';
    end if;
    perform net.http_post(
        url := cfg.url,
        body := '{}'::jsonb,
        headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || cfg.segreto));
    return 'chiamata';
end;
$$;
revoke all on function public.chiama_invia_coda() from public, anon, authenticated;
grant execute on function public.chiama_invia_coda() to service_role;

-- Si accende quando c'è il fornitore: dal SQL editor (o con la chiave di servizio).
create or replace function public.attiva_invio_coda(l_url text, il_segreto text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
    if coalesce(l_url, '') !~ '^https://' then
        raise exception 'Serve l''indirizzo https della funzione invia-coda' using errcode = '22023';
    end if;
    if length(coalesce(il_segreto, '')) < 24 then
        raise exception 'Il segreto deve avere almeno 24 caratteri' using errcode = '22023';
    end if;
    insert into public.config_invio_coda (id, url, segreto, attiva, aggiornata_il)
    values (true, l_url, il_segreto, true, now())
    on conflict (id) do update set url = excluded.url, segreto = excluded.segreto, attiva = true, aggiornata_il = now();
    perform cron.schedule('cria-invia-coda', '* * * * *', $job$select public.chiama_invia_coda()$job$);
    return 'acceso';
end;
$$;
revoke all on function public.attiva_invio_coda(text, text) from public, anon, authenticated;
grant execute on function public.attiva_invio_coda(text, text) to service_role;

create or replace function public.disattiva_invio_coda()
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
    update public.config_invio_coda set attiva = false, aggiornata_il = now() where id;
    if exists (select 1 from cron.job where jobname = 'cria-invia-coda') then
        perform cron.unschedule('cria-invia-coda');
    end if;
    return 'spento';
end;
$$;
revoke all on function public.disattiva_invio_coda() from public, anon, authenticated;
grant execute on function public.disattiva_invio_coda() to service_role;
