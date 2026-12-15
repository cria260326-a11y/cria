-- CRIA — Lotto 2a: regole di visibilità nel database (pratiche e documenti)
-- Una sola transazione: se qualcosa fallisce, non cambia niente.
begin;

-- 1. Regole attive: chi vede cosa
create table public.visibilita_regole (
    dato        text not null check (dato in ('pratiche','documenti')),
    funzione    text not null check (funzione in ('responsabile_operativo','istruttoria','incassi','assistenza','gestore_pratica','indennizzi','tesoreria','resp_amministrativo','resp_legale','resp_prodotto','direzione','dpo','marketing','it')),
    livello     text not null default 'nessuno' check (livello in ('nessuno','aggregati','assegnati','sotto_di_lui','tutto_lettura','tutto_modifica')),
    attiva_dal  timestamptz not null default now(),
    primary key (dato, funzione)
);

-- 2. Proposte e storico: nessuna riga si cancella
create table public.visibilita_proposte (
    id               bigint generated always as identity primary key,
    dato             text not null,
    funzione         text not null,
    livello_attuale  text not null,
    livello_proposto text not null check (livello_proposto in ('nessuno','aggregati','assegnati','sotto_di_lui','tutto_lettura','tutto_modifica')),
    motivo           text not null check (length(trim(motivo)) >= 10),
    proposta_da      uuid not null references public.persone (id),
    proposta_il      timestamptz not null default now(),
    stato            text not null default 'in_attesa' check (stato in ('in_attesa','approvata','respinta')),
    deciso_da        uuid references public.persone (id),
    deciso_il        timestamptz,
    motivo_decisione text,
    check (deciso_da is null or deciso_da <> proposta_da)
);

alter table public.visibilita_regole enable row level security;
alter table public.visibilita_proposte enable row level security;
create policy regole_lettura on public.visibilita_regole for select to authenticated
    using (public.e_admin() or public.ha_funzione('dpo'));
create policy proposte_lettura on public.visibilita_proposte for select to authenticated
    using (public.e_admin() or public.ha_funzione('dpo'));
revoke insert, update, delete on public.visibilita_regole, public.visibilita_proposte from anon, authenticated;

-- 3. Valori di partenza
insert into public.visibilita_regole (dato, funzione, livello) values
 ('pratiche','responsabile_operativo','tutto_modifica'), ('documenti','responsabile_operativo','tutto_lettura'),
 ('pratiche','istruttoria','assegnati'),                 ('documenti','istruttoria','assegnati'),
 ('pratiche','gestore_pratica','assegnati'),             ('documenti','gestore_pratica','assegnati'),
 ('pratiche','resp_legale','assegnati'),                 ('documenti','resp_legale','assegnati'),
 ('pratiche','indennizzi','assegnati'),                  ('documenti','indennizzi','nessuno'),
 ('pratiche','assistenza','assegnati'),                  ('documenti','assistenza','nessuno'),
 ('pratiche','incassi','tutto_lettura'),                 ('documenti','incassi','nessuno'),
 ('pratiche','tesoreria','tutto_lettura'),               ('documenti','tesoreria','nessuno'),
 ('pratiche','resp_amministrativo','tutto_lettura'),     ('documenti','resp_amministrativo','nessuno'),
 ('pratiche','resp_prodotto','aggregati'),               ('documenti','resp_prodotto','nessuno'),
 ('pratiche','direzione','aggregati'),                   ('documenti','direzione','nessuno'),
 ('pratiche','marketing','aggregati'),                   ('documenti','marketing','nessuno'),
 ('pratiche','dpo','tutto_lettura'),                     ('documenti','dpo','tutto_lettura'),
 ('pratiche','it','tutto_lettura'),                      ('documenti','it','nessuno');

-- 4. Chi può vedere questa riga?
create or replace function public.puo_vedere(il_dato text, il_tipo text, l_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
    select public.e_admin() or exists (
        select 1
        from public.ruoli r
        join public.visibilita_regole v on v.funzione = r.funzione and v.dato = il_dato
        where r.persona_id = public.mia_persona() and r.ruolo = 'interno'
          and (
            v.livello in ('tutto_lettura','tutto_modifica')
            or (v.livello = 'assegnati' and exists (
                  select 1 from public.assegnazioni a
                  where a.entita_tipo = il_tipo and a.entita_id = l_id and a.al is null
                    and a.persona_id = public.mia_persona()))
            or (v.livello = 'sotto_di_lui' and exists (
                  select 1 from public.assegnazioni a
                  where a.entita_tipo = il_tipo and a.entita_id = l_id and a.al is null
                    and (a.persona_id = public.mia_persona()
                         or a.persona_id in (select x.persona_id from public.ruoli x where x.responsabile = public.mia_persona()))))
          )
    );
$$;
revoke all on function public.puo_vedere(text,text,uuid) from public, anon;
grant execute on function public.puo_vedere(text,text,uuid) to authenticated;

-- 5. Il super admin propone
create or replace function public.proponi_visibilita(il_dato text, la_funzione text, il_livello text, il_motivo text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare attuale text; nuovo bigint;
begin
    if not public.e_admin() then raise exception 'Solo il super admin può proporre una regola'; end if;
    select livello into attuale from public.visibilita_regole where dato = il_dato and funzione = la_funzione;
    if attuale is null then raise exception 'Regola inesistente: %/%', il_dato, la_funzione; end if;
    insert into public.visibilita_proposte (dato, funzione, livello_attuale, livello_proposto, motivo, proposta_da)
    values (il_dato, la_funzione, attuale, il_livello, il_motivo, public.mia_persona()) returning id into nuovo;
    insert into public.audit_log (attore_id, attore_email, azione, entita_tipo, campo, prima, dopo, motivo)
    values (public.mia_persona(), public.email_attore(), 'visibilita_proposta', 'visibilita_regola', il_dato||'/'||la_funzione,
            to_jsonb(attuale), to_jsonb(il_livello), il_motivo);
    return nuovo;
end $$;

-- 6. Il DPO approva o respinge (non le proprie proposte)
create or replace function public.decidi_visibilita(la_proposta bigint, approva boolean, il_motivo text)
returns void language plpgsql security definer set search_path = '' as $$
declare p public.visibilita_proposte;
begin
    if not public.ha_funzione('dpo') then raise exception 'Solo il DPO può decidere'; end if;
    select * into p from public.visibilita_proposte where id = la_proposta and stato = 'in_attesa' for update;
    if not found then raise exception 'Proposta non trovata o già decisa'; end if;
    if p.proposta_da = public.mia_persona() then raise exception 'Non puoi decidere una tua proposta'; end if;
    update public.visibilita_proposte
       set stato = case when approva then 'approvata' else 'respinta' end,
           deciso_da = public.mia_persona(), deciso_il = now(), motivo_decisione = il_motivo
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
revoke all on function public.proponi_visibilita(text,text,text,text), public.decidi_visibilita(bigint,boolean,text) from public, anon;
grant execute on function public.proponi_visibilita(text,text,text,text), public.decidi_visibilita(bigint,boolean,text) to authenticated;

-- 7. La sicurezza di pratiche e documenti passa dalle regole
drop policy if exists pratiche_interni on public.pratiche;
create policy pratiche_interni on public.pratiche for select to authenticated
    using ((select public.puo_vedere('pratiche','pratica', id)));
drop policy if exists pratiche_immobili_interni on public.pratiche_immobili;
create policy pratiche_immobili_interni on public.pratiche_immobili for select to authenticated
    using ((select public.puo_vedere('pratiche','pratica', pratica_id)));
drop policy if exists documenti_interni on public.documenti;
create policy documenti_interni on public.documenti for select to authenticated
    using ((select public.puo_vedere('documenti', entita_tipo, entita_id)));

commit;

-- ANNULLO (solo se serve): rimette le regole di prima
-- begin;
-- drop policy pratiche_interni on public.pratiche;
-- create policy pratiche_interni on public.pratiche for select to authenticated using ((select public.e_interno()));
-- drop policy pratiche_immobili_interni on public.pratiche_immobili;
-- create policy pratiche_immobili_interni on public.pratiche_immobili for select to authenticated using ((select public.e_interno()));
-- drop policy documenti_interni on public.documenti;
-- create policy documenti_interni on public.documenti for select to authenticated using ((select public.e_interno()));
-- commit;
