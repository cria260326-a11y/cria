-- CRIA — 62: i registri dell'Amministrazione nel database
-- Cinque registri (fatture, fornitori, note spese, documenti, professionisti) in una sola tabella.
-- Scrivono admin, responsabile amministrativa e amministrazione; leggono anche commercialista, IT, direzione, DPO.
-- Passi riservati alla responsabile: da_pagare, emessa (nota di credito), ordinato, disdetto, approvata, chiuso, concluso.
-- Chi ha verificato una nota spese non la approva. Si può rieseguire.

create table if not exists public.registro_amministrativo (
    id            uuid primary key default gen_random_uuid(),
    registro      text not null check (registro in ('fatture', 'fornitori', 'noteSpese', 'documenti', 'professionisti')),
    dati          jsonb not null default '{}'::jsonb check (pg_column_size(dati) < 20000),
    stato         text not null,
    verificata_da uuid references public.persone (id),
    creata_da     uuid references public.persone (id),
    creata_il     timestamptz not null default now(),
    aggiornata_il timestamptz not null default now()
);
create index if not exists registro_amministrativo_registro_idx on public.registro_amministrativo (registro, creata_il);
alter table public.registro_amministrativo enable row level security;
-- Nessun accesso diretto: si passa dalle funzioni.

create or replace function public.registro_puo_scrivere()
returns boolean language sql stable security definer set search_path = '' as $$
    select public.e_admin() or public.ha_funzione('resp_amministrativo') or public.ha_funzione('amministrazione');
$$;

create or replace function public.registro_amministrativo_righe()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select case when (public.registro_puo_scrivere() or public.ha_funzione('commercialista') or public.ha_funzione('it')
                      or public.ha_funzione('direzione') or public.ha_funzione('dpo')) then (
        select coalesce(jsonb_agg(jsonb_build_object(
            'id', r.id::text, 'registro', r.registro, 'stato', r.stato,
            'verificataDa', (select public.id_con_account(p) from public.persone p where p.id = r.verificata_da)
        ) || r.dati order by r.creata_il), '[]'::jsonb)
        from public.registro_amministrativo r
    ) else '[]'::jsonb end;
$$;

create or replace function public.registro_amministrativo_aggiungi(il_registro text, i_dati jsonb, lo_stato text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare nuovo uuid;
begin
    if not public.registro_puo_scrivere() then
        raise exception 'Questa funzione legge soltanto' using errcode = '42501';
    end if;
    if il_registro not in ('fatture', 'fornitori', 'noteSpese', 'documenti', 'professionisti') or coalesce(lo_stato, '') = '' then
        raise exception 'Registro o stato non validi' using errcode = '22023';
    end if;
    insert into public.registro_amministrativo (registro, dati, stato, creata_da)
    values (il_registro, coalesce(i_dati, '{}'::jsonb), lo_stato, public.mia_persona())
    returning id into nuovo;
    return nuovo;
end;
$$;

create or replace function public.registro_amministrativo_avanza(la_riga uuid, il_stato text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    r public.registro_amministrativo;
    solo_resp boolean;
begin
    if not public.registro_puo_scrivere() then
        raise exception 'Questa funzione legge soltanto' using errcode = '42501';
    end if;
    select * into r from public.registro_amministrativo where id = la_riga for update;
    if not found then raise exception 'Riga non trovata' using errcode = 'P0002'; end if;
    solo_resp := il_stato in ('da_pagare', 'ordinato', 'disdetto', 'approvata', 'chiuso', 'concluso')
                 or (il_stato = 'emessa' and r.dati ->> 'tipo' = 'nota_credito');
    if solo_resp and not (public.e_admin() or public.ha_funzione('resp_amministrativo')) then
        raise exception 'Lo fa la responsabile amministrativa' using errcode = '42501';
    end if;
    if r.registro = 'noteSpese' and il_stato = 'approvata' and r.verificata_da = public.mia_persona() then
        raise exception 'Chi ha verificato non approva' using errcode = '42501';
    end if;
    update public.registro_amministrativo
       set stato = il_stato,
           verificata_da = case when il_stato = 'verificata' then public.mia_persona() else verificata_da end,
           aggiornata_il = now()
     where id = r.id;
end;
$$;

revoke all on function public.registro_puo_scrivere() from public, anon;
revoke all on function public.registro_amministrativo_righe() from public, anon;
revoke all on function public.registro_amministrativo_aggiungi(text, jsonb, text) from public, anon;
revoke all on function public.registro_amministrativo_avanza(uuid, text) from public, anon;
grant execute on function public.registro_amministrativo_righe() to authenticated;
grant execute on function public.registro_amministrativo_aggiungi(text, jsonb, text) to authenticated;
grant execute on function public.registro_amministrativo_avanza(uuid, text) to authenticated;
