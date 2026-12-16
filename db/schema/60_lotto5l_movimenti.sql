-- CRIA — 60: i movimenti del conto e l'abbinamento ai canoni nel database
-- Incassi carica i movimenti (registra_movimento_banca), il sistema li propone, Incassi conferma
-- (abbina_movimento): il canone del mese risulta rientrato in canoni_mese.
-- L'interruttore «abbinamento_senza_conferma» (impostazioni, spento) è già qui: quando si accende,
-- il collegamento automatico alla banca potrà abbinare da solo i casi certi.
-- Si può rieseguire.

insert into public.impostazioni (chiave, valore)
values ('abbinamento_senza_conferma', 'false'::jsonb)
on conflict (chiave) do nothing;

create or replace function public.registra_movimento_banca(la_data date, l_importo numeric, l_ordinante text, la_causale text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare nuovo uuid;
begin
    if not (public.e_admin() or public.ha_funzione('incassi')) then
        raise exception 'I movimenti li inserisce chi segue gli incassi' using errcode = '42501';
    end if;
    if l_importo is null or l_importo = 0 then
        raise exception 'Importo non valido' using errcode = '22023';
    end if;
    insert into public.movimenti_banca (data, importo, ordinante, causale)
    values (la_data, round(l_importo, 2), upper(trim(l_ordinante)), upper(trim(la_causale)))
    returning id into nuovo;
    return nuovo;
end;
$$;

create or replace function public.abbina_movimento(il_movimento uuid, il_contratto text, il_mese text, la_nota text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    m public.movimenti_banca;
    c public.contratti;
    ricevuto numeric;
    ultimo date;
begin
    if not (public.e_admin() or public.ha_funzione('incassi')) then
        raise exception 'Gli abbinamenti li conferma chi segue gli incassi' using errcode = '42501';
    end if;
    select * into m from public.movimenti_banca where id = il_movimento for update;
    if not found then raise exception 'Movimento non trovato' using errcode = 'P0002'; end if;
    if m.stato in ('abbinato_automatico', 'abbinato_manuale') then
        raise exception 'Il movimento è già abbinato' using errcode = '22023';
    end if;
    select * into c from public.contratti where codice_demo = il_contratto or id::text = il_contratto limit 1;
    if not found then raise exception 'Contratto non trovato' using errcode = 'P0002'; end if;
    if il_mese !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
        raise exception 'Mese non valido' using errcode = '22023';
    end if;

    update public.movimenti_banca
       set stato = 'abbinato_manuale', contratto_id = c.id, mese = il_mese,
           abbinato_da = public.mia_persona(), abbinato_il = now(), nota = la_nota
     where id = m.id;

    select coalesce(sum(importo), 0), max(data) into ricevuto, ultimo
      from public.movimenti_banca
     where contratto_id = c.id and mese = il_mese and stato in ('abbinato_automatico', 'abbinato_manuale');

    insert into public.canoni_mese (contratto_id, mese, importo_atteso, importo_ricevuto, pagato_il, giorno, metodo, stato, fonte)
    values (c.id, il_mese, c.canone, ricevuto, ultimo, extract(day from ultimo)::int, 'bonifico',
            case when ricevuto >= c.canone then 'confermato'::public.stato_pagamento else 'atteso'::public.stato_pagamento end,
            null)
    on conflict (contratto_id, mese) do update
       set importo_ricevuto = excluded.importo_ricevuto,
           pagato_il = excluded.pagato_il,
           giorno = excluded.giorno,
           metodo = excluded.metodo,
           stato = case when excluded.importo_ricevuto >= public.canoni_mese.importo_atteso
                        then 'confermato'::public.stato_pagamento else public.canoni_mese.stato end;
end;
$$;

create or replace function public.segna_non_abbinabile(il_movimento uuid, il_motivo text, la_nota text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    if not (public.e_admin() or public.ha_funzione('incassi')) then
        raise exception 'Gli abbinamenti li conferma chi segue gli incassi' using errcode = '42501';
    end if;
    update public.movimenti_banca
       set stato = 'non_abbinabile', abbinato_da = public.mia_persona(), abbinato_il = now(),
           nota = trim(coalesce(il_motivo, '') || ' ' || coalesce(la_nota, ''))
     where id = il_movimento and stato = 'da_abbinare';
    if not found then raise exception 'Il movimento non è in coda' using errcode = '22023'; end if;
end;
$$;

create or replace function public.movimenti_visibili()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select case when (public.e_admin() or public.ha_funzione('incassi') or public.ha_funzione('tesoreria')
                      or public.ha_funzione('resp_amministrativo') or public.ha_funzione('responsabile_operativo')) then (
        select coalesce(jsonb_agg(jsonb_build_object(
            'id', m.id::text, 'data', m.data, 'importo', m.importo, 'ordinante', m.ordinante, 'causale', m.causale,
            'registrato', jsonb_build_object('il', to_char(m.caricato_il, 'YYYY-MM-DD')),
            'stato', m.stato,
            'contrattoId', (select coalesce(c.codice_demo, c.id::text) from public.contratti c where c.id = m.contratto_id),
            'mese', m.mese,
            'da', (select public.id_con_account(p) from public.persone p where p.id = m.abbinato_da),
            'il', to_char(m.abbinato_il, 'YYYY-MM-DD'),
            'nota', m.nota
        ) order by m.data desc, m.caricato_il desc), '[]'::jsonb)
        from public.movimenti_banca m
    ) else '[]'::jsonb end;
$$;

revoke all on function public.registra_movimento_banca(date, numeric, text, text) from public, anon;
revoke all on function public.abbina_movimento(uuid, text, text, text) from public, anon;
revoke all on function public.segna_non_abbinabile(uuid, text, text) from public, anon;
revoke all on function public.movimenti_visibili() from public, anon;
grant execute on function public.registra_movimento_banca(date, numeric, text, text) to authenticated;
grant execute on function public.abbina_movimento(uuid, text, text, text) to authenticated;
grant execute on function public.segna_non_abbinabile(uuid, text, text) to authenticated;
grant execute on function public.movimenti_visibili() to authenticated;
