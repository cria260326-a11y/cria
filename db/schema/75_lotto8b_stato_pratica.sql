-- CRIA — 75 · Lotto 8b: le regole dei colori della pratica (verde, giallo, rosso).
-- Le imposta l'Amministrazione; il colore si calcola da solo. Stanno in «impostazioni», già leggibile dagli interni.
-- Si può rieseguire.

insert into public.impostazioni (chiave, valore)
values ('regole_stato_pratica', '{"toleranzaRata": 5, "rateSaltatePerRosso": 1}'::jsonb)
on conflict (chiave) do nothing;

create or replace function public.imposta_regole_stato_pratica(la_tolleranza integer, le_rate integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    if not (public.e_admin() or public.ha_funzione('resp_amministrativo') or public.ha_funzione('amministrazione')) then
        raise exception 'Le regole dei colori le imposta l''Amministrazione' using errcode = '42501';
    end if;
    if la_tolleranza is null or la_tolleranza < 0 or la_tolleranza > 30 then
        raise exception 'I giorni di tolleranza vanno da 0 a 30' using errcode = '22023';
    end if;
    if le_rate is null or le_rate < 1 or le_rate > 6 then
        raise exception 'Le rate saltate vanno da 1 a 6' using errcode = '22023';
    end if;
    insert into public.impostazioni (chiave, valore, aggiornato_da, aggiornato_il)
    values ('regole_stato_pratica', jsonb_build_object('toleranzaRata', la_tolleranza, 'rateSaltatePerRosso', le_rate), public.mia_persona(), now())
    on conflict (chiave) do update set valore = excluded.valore, aggiornato_da = excluded.aggiornato_da, aggiornato_il = now();
end;
$$;

revoke all on function public.imposta_regole_stato_pratica(integer, integer) from public, anon;
grant execute on function public.imposta_regole_stato_pratica(integer, integer) to authenticated;
