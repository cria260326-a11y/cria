-- CRIA — 56: la chiusura del mese senza incasso apre da sola la pratica e l'indennizzo
-- Come si assegna il credit manager è un'impostazione (impostazioni), non una regola nel codice:
--   meno_pratiche  va a chi ha meno pratiche aperte (default)
--   fisso          va sempre a una persona scelta
-- Si può rieseguire.

create table if not exists public.impostazioni (
    chiave          text primary key,
    valore          jsonb not null,
    aggiornato_da   uuid references public.persone (id) on delete set null,
    aggiornato_il   timestamptz not null default now()
);
alter table public.impostazioni enable row level security;
drop policy if exists impostazioni_interni on public.impostazioni;
create policy impostazioni_interni on public.impostazioni for select to authenticated using (public.e_interno());

insert into public.impostazioni (chiave, valore)
values ('assegnazione_credit_manager', '{"modo": "meno_pratiche", "gestore": null}'::jsonb)
on conflict (chiave) do nothing;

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
          join public.ruoli r on r.persona_id = p.id and r.ruolo = 'interno' and r.funzione = 'gestore_pratica'
         where coalesce(p.codice_demo, p.id::text) = imp ->> 'gestore';
        if scelto is not null then return scelto; end if;
    end if;
    select r.persona_id into scelto
      from public.ruoli r
     where r.ruolo = 'interno' and r.funzione = 'gestore_pratica'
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
        select 1 from public.persone p join public.ruoli r on r.persona_id = p.id and r.ruolo = 'interno' and r.funzione = 'gestore_pratica'
         where coalesce(p.codice_demo, p.id::text) = il_gestore) then
        raise exception 'Scegli un credit manager' using errcode = '22023';
    end if;
    insert into public.impostazioni (chiave, valore, aggiornato_da, aggiornato_il)
    values ('assegnazione_credit_manager', jsonb_build_object('modo', il_modo, 'gestore', case when il_modo = 'fisso' then il_gestore end), public.mia_persona(), now())
    on conflict (chiave) do update set valore = excluded.valore, aggiornato_da = excluded.aggiornato_da, aggiornato_il = now();
end;
$$;

-- Alla chiusura del mese: ogni canone non pagato di un contratto con garanzia, senza contestazione aperta
-- e senza pratica, apre la pratica di morosità assegnata al credit manager; con la copertura attiva nasce
-- anche l'indennizzo da istruire. Lo lancia il cron; l'admin può rilanciarlo a mano.
create or replace function public.chiudi_mese_morosita(il_mese text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    k record;
    pratica uuid;
    gestore uuid;
    quante integer := 0;
begin
    if auth.uid() is not null and not public.e_admin() then
        raise exception 'La chiusura del mese la fa il sistema' using errcode = '42501';
    end if;
    for k in
        select c.id as contratto_id, c.codice, c.canone, cm.importo_atteso,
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
        values ('mor-' || k.codice || '-' || il_mese, k.contratto_id, current_date, gestore, current_date, 'aperta', array[il_mese], 1, coalesce(k.importo_atteso, k.canone))
        on conflict (codice) do nothing
        returning id into pratica;
        if pratica is null then continue; end if;
        update public.canoni_mese set stato = 'insoluto', aggiornato_il = now() where contratto_id = k.contratto_id and mese = il_mese;
        if gestore is not null then
            insert into public.assegnazioni (entita_tipo, entita_id, persona_id, tipo, motivo)
            values ('morosita', pratica, gestore, 'gestore', 'Chiusura del mese: assegnazione automatica');
        end if;
        if k.copertura = 'attiva' and k.locatore is not null then
            insert into public.indennizzi (morosita_id, mese, importo, beneficiario_id, stato)
            values (pratica, il_mese, coalesce(k.importo_atteso, k.canone), k.locatore, 'da_disporre');
        end if;
        quante := quante + 1;
    end loop;
    return quante;
end;
$$;

revoke all on function public.scegli_credit_manager() from public, anon, authenticated;
revoke all on function public.imposta_assegnazione_credit_manager(text, text) from public, anon;
grant execute on function public.imposta_assegnazione_credit_manager(text, text) to authenticated;
revoke all on function public.chiudi_mese_morosita(text) from public, anon;
grant execute on function public.chiudi_mese_morosita(text) to authenticated;

-- Ogni 12 del mese, subito dopo cria-chiusura-mese (che scrive i «non rilevato»), alle 00:40 UTC.
select cron.schedule('cria-apertura-pratiche', '40 0 12 * *',
    $job$select public.chiudi_mese_morosita(to_char(now(), 'YYYY-MM'))$job$);
