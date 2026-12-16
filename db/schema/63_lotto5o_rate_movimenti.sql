-- CRIA — 63: le rate del piano di rientro si abbinano ai movimenti del conto
-- Incassi abbina un bonifico a una rata del piano accettato: la rata risulta pagata e il recupero entra
-- nella pratica (recuperi, fonte «rata»). Quando l'ultima rata è pagata il piano è completato.
-- Si può rieseguire.

alter table public.movimenti_banca add column if not exists morosita_id uuid references public.pratiche_morosita (id) on delete set null;
alter table public.movimenti_banca add column if not exists rata_numero integer;

create or replace function public.abbina_movimento_rata(il_movimento uuid, la_pratica text, la_rata integer, la_nota text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    m public.movimenti_banca;
    p public.pratiche_morosita;
    pi public.piani_rientro;
    r public.rate_rientro;
begin
    if not (public.e_admin() or public.ha_funzione('incassi')) then
        raise exception 'Gli abbinamenti li conferma chi segue gli incassi' using errcode = '42501';
    end if;
    select * into m from public.movimenti_banca where id = il_movimento for update;
    if not found then raise exception 'Movimento non trovato' using errcode = 'P0002'; end if;
    if m.stato in ('abbinato_automatico', 'abbinato_manuale') then
        raise exception 'Il movimento è già abbinato' using errcode = '22023';
    end if;
    select * into p from public.pratiche_morosita where codice = la_pratica or id::text = la_pratica limit 1;
    if not found then raise exception 'Pratica non trovata' using errcode = 'P0002'; end if;
    select * into pi from public.piani_rientro
     where morosita_id = p.id and respinto_il is null and sostituito_il is null and accettato_il is not null
     order by proposto_il desc limit 1;
    if not found then raise exception 'La pratica non ha un piano accettato' using errcode = '22023'; end if;
    select * into r from public.rate_rientro where piano_id = pi.id and numero = la_rata for update;
    if not found then raise exception 'Rata non trovata' using errcode = 'P0002'; end if;
    if r.pagata_il is not null then raise exception 'La rata è già pagata' using errcode = '22023'; end if;

    update public.movimenti_banca
       set stato = 'abbinato_manuale', contratto_id = p.contratto_id, morosita_id = p.id, rata_numero = r.numero,
           abbinato_da = public.mia_persona(), abbinato_il = now(), nota = la_nota
     where id = m.id;
    update public.rate_rientro set pagata_il = m.data, importo_pagato = m.importo, stato = 'pagata' where id = r.id;
    insert into public.recuperi (morosita_id, rata_id, data, importo, fonte, nota)
    values (p.id, r.id, m.data, m.importo, 'rata', la_nota);
    if not exists (select 1 from public.rate_rientro where piano_id = pi.id and pagata_il is null) then
        update public.piani_rientro set stato = 'completato' where id = pi.id;
    end if;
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
            'morositaId', (select coalesce(p.codice, p.id::text) from public.pratiche_morosita p where p.id = m.morosita_id),
            'rata', m.rata_numero,
            'da', (select public.id_con_account(p) from public.persone p where p.id = m.abbinato_da),
            'il', to_char(m.abbinato_il, 'YYYY-MM-DD'),
            'nota', m.nota
        ) order by m.data desc, m.caricato_il desc), '[]'::jsonb)
        from public.movimenti_banca m
    ) else '[]'::jsonb end;
$$;

revoke all on function public.abbina_movimento_rata(uuid, text, integer, text) from public, anon;
grant execute on function public.abbina_movimento_rata(uuid, text, integer, text) to authenticated;
