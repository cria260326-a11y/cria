-- Correzione: p7_esito_lettura aggiungeva le anomalie con || (errore 22P02); ora usa array_append.
create or replace function public.p7_esito_lettura(la_ricevuta uuid, la_lettura jsonb)
returns text language plpgsql security definer set search_path = ''
as $$
declare
    r public.ricevute_p7; p public.persone; l jsonb := coalesce(la_lettura, '{}'::jsonb);
    imp numeric; dt date; cert numeric; nomi text; prec numeric; dubbi text[] := '{}'; inizio date; esito text; gg int;
begin
    select * into r from public.ricevute_p7 where id = la_ricevuta and stato in ('in_lettura', 'da_verificare');
    if r.id is null then return 'ignorata'; end if;
    select * into p from public.persone where id = r.persona_id;
    begin imp := nullif(l ->> 'importo', '')::numeric; exception when others then imp := null; end;
    begin dt := nullif(l ->> 'data_pagamento', '')::date; exception when others then dt := null; end;
    begin cert := coalesce(nullif(l ->> 'certezza', '')::numeric, 0); exception when others then cert := 0; end;
    inizio := (r.mese || '-01')::date;
    if not coalesce((l ->> 'leggibile')::boolean, false) then dubbi := array_append(dubbi, 'Ricevuta poco leggibile'); end if;
    if cert < 0.85 then dubbi := array_append(dubbi, 'Lettura poco sicura'); end if;
    if imp is null or imp <= 0 then dubbi := array_append(dubbi, 'Importo non letto'); end if;
    if dt is null then dubbi := array_append(dubbi, 'Data non letta');
    elsif dt < inizio or dt > inizio + interval '45 days' then dubbi := array_append(dubbi, 'La data non corrisponde al mese'); end if;
    nomi := lower(coalesce(l ->> 'intestatario', ''));
    if nomi = '' or not (nomi like '%' || lower(coalesce(p.cognome, p.ragione_sociale, '#')) || '%') then
        dubbi := array_append(dubbi, 'Il nome non corrisponde');
    end if;
    select importo into prec from public.ricevute_p7
     where persona_id = r.persona_id and stato = 'pagato' and mese < r.mese order by mese desc limit 1;
    if prec is not null and imp is not null and abs(imp - prec) > prec * 0.05 then dubbi := array_append(dubbi, 'L’importo cambia rispetto al mese scorso'); end if;

    if array_length(dubbi, 1) is null then
        gg := least(31, (dt - inizio) + 1);
        update public.ricevute_p7 set stato = 'pagato', lettura = l, importo = imp, pagato_il = dt, giorno = gg,
               automatica = true, motivo = null, letta_il = now() where id = r.id;
        esito := 'pagato';
    else
        update public.ricevute_p7 set stato = 'da_verificare', lettura = l, importo = imp, pagato_il = dt,
               motivo = array_to_string(dubbi, '; '), letta_il = now() where id = r.id;
        esito := 'da_verificare';
    end if;
    return esito;
end;
$$;

revoke all on function public.p7_esito_lettura(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.p7_esito_lettura(uuid, jsonb) to service_role;
