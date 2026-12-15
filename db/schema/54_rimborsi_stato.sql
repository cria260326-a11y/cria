-- CRIA — 54: lo stato dei rimborsi in uscita (disposto, autorizzato, eseguito) resta nel database
-- Il rimborso del resto dell'istruttoria sta nella pratica (dati.pagamento.rimborso).
-- Qui gli si scrivono le tre firme, con la regola «chi dispone non autorizza».
-- Si può rieseguire.

create or replace function public.passo_rimborso(la_pratica uuid, il_passo text, il_riferimento text default null, il_motivo text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    r jsonb;
    ora text := to_char(current_date, 'YYYY-MM-DD');
    io text := public.mia_persona()::text;
begin
    select dati #> '{pagamento,rimborso}' into r from public.pratiche where id = la_pratica for update;
    if r is null or coalesce((r ->> 'importo')::numeric, 0) <= 0 then
        raise exception 'Questa pratica non ha un rimborso' using errcode = 'P0002';
    end if;

    if il_passo = 'disponi' then
        if not (public.e_admin() or public.ha_funzione('tesoreria')) then
            raise exception 'I bonifici li dispone la tesoreria' using errcode = '42501';
        end if;
        if r ? 'dispostoIl' and r ->> 'dispostoIl' is not null then
            raise exception 'Il bonifico non è più da disporre' using errcode = '22023';
        end if;
        r := r || jsonb_build_object('dispostoDa', io, 'dispostoIl', ora);
    elsif il_passo = 'autorizza' then
        if not (public.e_admin() or public.ha_funzione('resp_amministrativo')) then
            raise exception 'I pagamenti li autorizza la responsabile amministrativa' using errcode = '42501';
        end if;
        if r ->> 'dispostoIl' is null or r ->> 'autorizzatoIl' is not null then
            raise exception 'Il bonifico non è in attesa di autorizzazione' using errcode = '22023';
        end if;
        if r ->> 'dispostoDa' = io then
            raise exception 'Chi dispone non autorizza: serve un''altra persona' using errcode = '42501';
        end if;
        r := r || jsonb_build_object('autorizzatoDa', io, 'autorizzatoIl', ora);
    elsif il_passo = 'rimanda' then
        if not (public.e_admin() or public.ha_funzione('resp_amministrativo')) then
            raise exception 'I pagamenti li autorizza la responsabile amministrativa' using errcode = '42501';
        end if;
        if r ->> 'dispostoIl' is null or r ->> 'autorizzatoIl' is not null then
            raise exception 'Il bonifico non è in attesa di autorizzazione' using errcode = '22023';
        end if;
        if r ->> 'dispostoDa' = io then
            raise exception 'Chi dispone non rimanda indietro il suo bonifico' using errcode = '42501';
        end if;
        if coalesce(length(trim(il_motivo)), 0) < 3 then
            raise exception 'Scrivi perché lo rimandi indietro' using errcode = '22023';
        end if;
        r := (r - 'dispostoDa' - 'dispostoIl') || jsonb_build_object('rimandi',
            coalesce(r -> 'rimandi', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                'da', io, 'il', ora, 'motivo', trim(il_motivo), 'dispostoDa', r ->> 'dispostoDa')));
    elsif il_passo = 'esegui' then
        if not (public.e_admin() or public.ha_funzione('tesoreria')) then
            raise exception 'I bonifici li esegue la tesoreria' using errcode = '42501';
        end if;
        if r ->> 'autorizzatoIl' is null or r ->> 'eseguitoIl' is not null then
            raise exception 'Si esegue solo un bonifico autorizzato' using errcode = '22023';
        end if;
        r := r || jsonb_build_object('eseguitoDa', io, 'eseguitoIl', ora, 'riferimento', il_riferimento);
    else
        raise exception 'Passo non valido' using errcode = '22023';
    end if;

    update public.pratiche
       set dati = jsonb_set(dati, '{pagamento,rimborso}', r), aggiornato_il = now()
     where id = la_pratica;
end;
$$;

revoke all on function public.passo_rimborso(uuid, text, text, text) from public, anon;
grant execute on function public.passo_rimborso(uuid, text, text, text) to authenticated;
