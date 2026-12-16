-- CRIA — 59: bonifici dei canoni e delle provvigioni nel database
-- Le tre firme (dispone, autorizza, esegue) si scrivono su bonifici_uscita, con la regola
-- «chi dispone non autorizza». Si possono leggere con bonifici_da_pagare().
-- Le righe nascono quando incassi e vendite sono nel database: qui c'è solo la catena di firme.
-- Si può rieseguire.

alter table public.bonifici_uscita add column if not exists eseguito_da uuid references public.persone (id) on delete set null;
alter table public.bonifici_uscita add column if not exists rimandi jsonb not null default '[]'::jsonb;

create or replace function public.passo_bonifico(il_bonifico uuid, il_passo text, il_riferimento text default null, il_motivo text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    b public.bonifici_uscita;
    io uuid := public.mia_persona();
begin
    select * into b from public.bonifici_uscita where id = il_bonifico for update;
    if not found then
        raise exception 'Bonifico non trovato' using errcode = 'P0002';
    end if;

    if il_passo = 'disponi' then
        if not (public.e_admin() or public.ha_funzione('tesoreria')) then
            raise exception 'I bonifici li dispone la tesoreria' using errcode = '42501';
        end if;
        if b.stato <> 'da_disporre' then
            raise exception 'Il bonifico non è più da disporre' using errcode = '22023';
        end if;
        update public.bonifici_uscita set stato = 'disposto', disposto_da = io, disposto_il = now() where id = b.id;
    elsif il_passo = 'autorizza' then
        if not (public.e_admin() or public.ha_funzione('resp_amministrativo')) then
            raise exception 'I pagamenti li autorizza la responsabile amministrativa' using errcode = '42501';
        end if;
        if b.stato <> 'disposto' then
            raise exception 'Il bonifico non è in attesa di autorizzazione' using errcode = '22023';
        end if;
        if b.disposto_da = io then
            raise exception 'Chi dispone non autorizza: serve un''altra persona' using errcode = '42501';
        end if;
        update public.bonifici_uscita set stato = 'autorizzato', autorizzato_da = io, autorizzato_il = now() where id = b.id;
    elsif il_passo = 'rimanda' then
        if not (public.e_admin() or public.ha_funzione('resp_amministrativo')) then
            raise exception 'I pagamenti li autorizza la responsabile amministrativa' using errcode = '42501';
        end if;
        if b.stato <> 'disposto' then
            raise exception 'Il bonifico non è in attesa di autorizzazione' using errcode = '22023';
        end if;
        if b.disposto_da = io then
            raise exception 'Chi dispone non rimanda indietro il suo bonifico' using errcode = '42501';
        end if;
        if coalesce(length(trim(il_motivo)), 0) < 3 then
            raise exception 'Scrivi perché lo rimandi indietro' using errcode = '22023';
        end if;
        update public.bonifici_uscita
           set stato = 'da_disporre', disposto_da = null, disposto_il = null,
               rimandi = rimandi || jsonb_build_array(jsonb_build_object(
                   'da', io::text, 'il', to_char(current_date, 'YYYY-MM-DD'), 'motivo', trim(il_motivo), 'dispostoDa', b.disposto_da::text))
         where id = b.id;
    elsif il_passo = 'esegui' then
        if not (public.e_admin() or public.ha_funzione('tesoreria')) then
            raise exception 'I bonifici li esegue la tesoreria' using errcode = '42501';
        end if;
        if b.stato <> 'autorizzato' then
            raise exception 'Si esegue solo un bonifico autorizzato' using errcode = '22023';
        end if;
        update public.bonifici_uscita
           set stato = 'eseguito', eseguito_il = current_date, eseguito_da = io, riferimento = il_riferimento
         where id = b.id;
    else
        raise exception 'Passo non valido' using errcode = '22023';
    end if;
end;
$$;

revoke all on function public.passo_bonifico(uuid, text, text, text) from public, anon;
grant execute on function public.passo_bonifico(uuid, text, text, text) to authenticated;

create or replace function public.bonifici_da_pagare()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select case when public.e_interno() then (
        select coalesce(jsonb_agg(jsonb_build_object(
            'id', b.id::text,
            'bonificoDb', b.id,
            'tipo', b.tipo,
            'beneficiarioId', coalesce((select public.id_con_account(p) from public.persone p where p.id = b.beneficiario_id), b.beneficiario_id::text),
            'beneficiario', coalesce(b.intestatario, (select coalesce(p.ragione_sociale, trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, ''))) from public.persone p where p.id = b.beneficiario_id), 'Beneficiario'),
            'contrattoId', (select coalesce(c.codice_demo, c.id::text) from public.contratti c where c.id = b.contratto_id),
            'mese', b.mese,
            'importo', b.importo,
            'iban', b.iban,
            'causale', b.causale,
            'natoIl', to_char(b.creato_il, 'YYYY-MM-DD'),
            'dispostoDa', (select public.id_con_account(p) from public.persone p where p.id = b.disposto_da),
            'dispostoIl', to_char(b.disposto_il, 'YYYY-MM-DD'),
            'autorizzatoDa', (select public.id_con_account(p) from public.persone p where p.id = b.autorizzato_da),
            'autorizzatoIl', to_char(b.autorizzato_il, 'YYYY-MM-DD'),
            'eseguitoDa', (select public.id_con_account(p) from public.persone p where p.id = b.eseguito_da),
            'eseguitoIl', to_char(b.eseguito_il, 'YYYY-MM-DD'),
            'riferimento', b.riferimento,
            'rimandi', b.rimandi
        ) order by b.creato_il), '[]'::jsonb)
        from public.bonifici_uscita b
        where b.tipo in ('canone', 'provvigione')
    ) else '[]'::jsonb end;
$$;

revoke all on function public.bonifici_da_pagare() from public, anon;
grant execute on function public.bonifici_da_pagare() to authenticated;
