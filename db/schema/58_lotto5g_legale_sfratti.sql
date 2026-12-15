-- CRIA — 58: il passaggio al legale e lo sfratto stanno nel database.
-- Richiesta e decisione stanno in pratiche_morosita.dati -> 'passaggiLegale' (l'ultima è quella corrente);
-- tappe ed esito dello sfratto in dati -> 'sfratto'. Si può rieseguire.

create or replace function public.chiedi_passaggio_legale(la_morosita uuid, il_motivo text, la_nota text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare m public.pratiche_morosita; d jsonb; io text;
begin
    if not (public.e_admin() or public.ha_funzione('gestore_pratica')) then
        raise exception 'Il passaggio lo chiede il credit manager' using errcode = '42501';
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

create or replace function public.decidi_passaggio_legale(la_morosita uuid, la_decisione text, la_nota text default null, il_motivo text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare m public.pratiche_morosita; d jsonb; arr jsonb; ultima jsonb; io text; avv text;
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
    -- L'avvocato in convenzione: la persona con ruolo avvocato (se non c'è ancora, resta da assegnare).
    select public.id_con_account(p) into avv from public.persone p
      join public.ruoli r on r.persona_id = p.id and r.ruolo = 'avvocato' order by p.id limit 1;
    arr := arr || jsonb_build_array(ultima || jsonb_build_object(
        'decisione', la_decisione, 'decisoDa', io, 'decisoIl', to_char(current_date, 'YYYY-MM-DD'),
        'notaDecisione', coalesce(btrim(la_nota), ''),
        'avvocatoId', case when la_decisione = 'passata' then avv else null end));
    update public.pratiche_morosita
       set dati = d || jsonb_build_object('passaggiLegale', arr),
           stato = case when la_decisione = 'passata' then 'passata_al_legale' else stato end
     where id = la_morosita;
end $$;

-- Tappe ed esito: li scrive l'avvocato a cui la pratica è affidata (o l'admin).
create or replace function public.sfratto_pratica(la_morosita uuid, l_azione text, la_tappa text default null, la_data date default null, l_esito text default null, la_nota text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare m public.pratiche_morosita; d jsonb; ultima jsonb; io text; s jsonb;
begin
    select * into m from public.pratiche_morosita where id = la_morosita for update;
    if not found or m.chiusa_il is not null or m.stato <> 'passata_al_legale' then
        raise exception 'Pratica non trovata, chiusa o non al legale' using errcode = 'P0002';
    end if;
    d := coalesce(m.dati, '{}'::jsonb);
    ultima := (d -> 'passaggiLegale') -> (jsonb_array_length(d -> 'passaggiLegale') - 1);
    select public.id_con_account(p) into io from public.persone p where p.id = public.mia_persona();
    if not (public.e_admin() or (io is not null and ultima ->> 'avvocatoId' = io)) then
        raise exception 'Questa pratica non è affidata a te' using errcode = '42501';
    end if;
    s := coalesce(d -> 'sfratto', jsonb_build_object('tappe', '[]'::jsonb));
    if l_azione = 'tappa' then
        if la_tappa not in ('intimazione', 'udienza', 'provvedimento', 'accesso') then
            raise exception 'Scegli la tappa' using errcode = '22023';
        end if;
        if la_data is null or la_data > current_date then
            raise exception 'Scrivi la data della tappa, non nel futuro' using errcode = '22023';
        end if;
        s := s || jsonb_build_object('tappe', coalesce(s -> 'tappe', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
            'tappa', la_tappa, 'il', to_char(la_data, 'YYYY-MM-DD'), 'nota', coalesce(btrim(la_nota), ''), 'da', io)));
        update public.pratiche_morosita set dati = d || jsonb_build_object('sfratto', s) where id = la_morosita;
    elsif l_azione = 'chiudi' then
        if l_esito not in ('rilascio', 'saldo') then
            raise exception 'Scegli come è finita' using errcode = '22023';
        end if;
        s := s || jsonb_build_object('esito', l_esito, 'chiusoIl', to_char(current_date, 'YYYY-MM-DD'), 'nota', coalesce(btrim(la_nota), ''));
        update public.pratiche_morosita
           set dati = d || jsonb_build_object('sfratto', s), stato = 'chiusa', chiusa_il = current_date, esito = 'sfratto_' || l_esito
         where id = la_morosita;
    else
        raise exception 'Azione sconosciuta' using errcode = '22023';
    end if;
end $$;

revoke all on function public.chiedi_passaggio_legale(uuid, text, text) from public, anon;
grant execute on function public.chiedi_passaggio_legale(uuid, text, text) to authenticated;
revoke all on function public.decidi_passaggio_legale(uuid, text, text, text) from public, anon;
grant execute on function public.decidi_passaggio_legale(uuid, text, text, text) to authenticated;
revoke all on function public.sfratto_pratica(uuid, text, text, date, text, text) from public, anon;
grant execute on function public.sfratto_pratica(uuid, text, text, date, text, text) to authenticated;
