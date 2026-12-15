-- CRIA — 55: la dilazione la concede il credit manager col suo mandato; le richieste al credit manager
-- La dilazione nasce già approvata (nessuna seconda firma): il tracciato la riconosce perché chi approva
-- è chi ha proposto. Le richieste dell'operatore al credit manager stanno nella pratica (dati.richieste).
-- Si può rieseguire.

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

    -- Mandato del credit manager: il piano nasce approvato, senza seconda firma.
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
    if not (public.e_admin() or public.ha_funzione('incassi') or public.ha_funzione('assistenza') or public.ha_funzione('responsabile_operativo')) then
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

create or replace function public.rispondi_credit_manager(la_morosita uuid, la_richiesta text, il_testo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    d jsonb;
    nuove jsonb;
    io text;
begin
    if not (public.e_admin() or public.ha_funzione('gestore_pratica')) then
        raise exception 'Risponde il credit manager' using errcode = '42501';
    end if;
    if il_testo is null or btrim(il_testo) = '' then
        raise exception 'La risposta è vuota' using errcode = '22023';
    end if;
    select dati into d from public.pratiche_morosita where id = la_morosita for update;
    if not found then
        raise exception 'Pratica non trovata' using errcode = 'P0002';
    end if;
    if not exists (select 1 from jsonb_array_elements(coalesce(d -> 'richieste', '[]'::jsonb)) x where x ->> 'id' = la_richiesta and x ->> 'risposta' is null) then
        raise exception 'La richiesta non c''è o ha già una risposta' using errcode = 'P0002';
    end if;
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    select jsonb_agg(case when x ->> 'id' = la_richiesta
                          then x || jsonb_build_object('risposta', btrim(il_testo), 'rispostaDa', io, 'rispostaIl', to_char(current_date, 'YYYY-MM-DD'))
                          else x end)
      into nuove
      from jsonb_array_elements(d -> 'richieste') x;
    update public.pratiche_morosita
       set dati = d || jsonb_build_object('richieste', nuove), aggiornato_il = now()
     where id = la_morosita;
end;
$$;

revoke all on function public.chiedi_credit_manager(uuid, text) from public, anon;
grant execute on function public.chiedi_credit_manager(uuid, text) to authenticated;
revoke all on function public.rispondi_credit_manager(uuid, text, text) from public, anon;
grant execute on function public.rispondi_credit_manager(uuid, text, text) to authenticated;
