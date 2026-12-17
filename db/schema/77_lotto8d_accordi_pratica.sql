-- CRIA — 77 · Lotto 8d: gli accordi si caricano nel software.
-- L'accordo firmato con il cliente (anche quello stipulato dall'avvocato) si carica sulla pratica, così il gestore pratiche
-- può controllare che il cliente lo rispetti. Il file sta nel magazzino «documenti», nella cartella di chi lo carica.
-- Lo caricano il gestore pratiche, il credit manager, il responsabile legale e l'avvocato della pratica; lo leggono gli interni
-- e l'avvocato della pratica. Si può rieseguire.

create table if not exists public.accordi_pratica (
    id           uuid primary key default gen_random_uuid(),
    morosita_id  uuid not null references public.pratiche_morosita (id) on delete cascade,
    caricato_da  uuid not null references public.persone (id),
    caricato_il  timestamptz not null default now(),
    descrizione  text,
    percorso     text not null,
    nome_file    text not null
);
create index if not exists accordi_pratica_morosita_idx on public.accordi_pratica (morosita_id, caricato_il desc);
alter table public.accordi_pratica enable row level security;
-- Nessuna policy: si legge e si scrive solo con le funzioni qui sotto.

create or replace function public.carica_accordo_pratica(la_morosita uuid, il_percorso text, il_nome text, la_descrizione text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare nuovo uuid;
begin
    if not (public.e_admin() or public.ha_funzione('istruttoria') or public.ha_funzione('gestore_pratica') or public.ha_funzione('resp_legale')
            or public.avvocato_della_pratica(la_morosita)) then
        raise exception 'L''accordo lo carica chi segue la pratica' using errcode = '42501';
    end if;
    if not exists (select 1 from public.pratiche_morosita where id = la_morosita) then
        raise exception 'Pratica non trovata' using errcode = 'P0002';
    end if;
    if il_percorso is null or btrim(il_percorso) = '' or il_nome is null or btrim(il_nome) = '' then
        raise exception 'Manca il file' using errcode = '22023';
    end if;
    insert into public.accordi_pratica (morosita_id, caricato_da, descrizione, percorso, nome_file)
    values (la_morosita, public.mia_persona(), nullif(btrim(la_descrizione), ''), il_percorso, il_nome)
    returning id into nuovo;
    return nuovo;
end;
$$;

create or replace function public.accordi_pratica_elenco(la_morosita uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
    if not (public.e_interno() or public.avvocato_della_pratica(la_morosita)) then
        raise exception 'Non autorizzato' using errcode = '42501';
    end if;
    return (select coalesce(jsonb_agg(jsonb_build_object(
        'id', a.id::text, 'il', a.caricato_il, 'descrizione', a.descrizione, 'percorso', a.percorso, 'nomeFile', a.nome_file,
        'chi', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = a.caricato_da)
    ) order by a.caricato_il desc), '[]'::jsonb)
      from public.accordi_pratica a where a.morosita_id = la_morosita);
end;
$$;

revoke all on function public.carica_accordo_pratica(uuid, text, text, text) from public, anon;
revoke all on function public.accordi_pratica_elenco(uuid) from public, anon;
grant execute on function public.carica_accordo_pratica(uuid, text, text, text) to authenticated;
grant execute on function public.accordi_pratica_elenco(uuid) to authenticated;
