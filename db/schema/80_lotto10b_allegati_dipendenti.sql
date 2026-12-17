-- CRIA — 80 · Lotto 10b: allegati nella scheda del dipendente (contratto, documenti).
-- Magazzino privato SEPARATO («personale»): lo vedono solo admin, Responsabile amministrativo e Tesoreria; non il personale interno in generale.
-- Si può rieseguire.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('personale', 'personale', false, 15728640, array['application/pdf', 'image/jpeg', 'image/png'])
on conflict (id) do update set public = false, file_size_limit = 15728640, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists personale_carica on storage.objects;
create policy personale_carica on storage.objects for insert to authenticated
    with check (bucket_id = 'personale' and (select public.e_paghe()));
drop policy if exists personale_leggi on storage.objects;
create policy personale_leggi on storage.objects for select to authenticated
    using (bucket_id = 'personale' and (select public.e_paghe_vista()));
drop policy if exists personale_togli on storage.objects;
create policy personale_togli on storage.objects for delete to authenticated
    using (bucket_id = 'personale' and (select public.e_paghe()));

create table if not exists public.dipendenti_documenti (
    id uuid primary key default gen_random_uuid(),
    dipendente_id uuid not null references public.dipendenti (id) on delete cascade,
    titolo text not null,
    percorso text not null unique,
    nome_file text not null,
    caricato_da uuid,
    caricato_il timestamptz not null default now()
);
alter table public.dipendenti_documenti enable row level security;

create or replace function public.dipendente_documenti_elenco(il_dipendente uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not public.e_paghe_vista() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id::text, 'titolo', x.titolo, 'percorso', x.percorso, 'nomeFile', x.nome_file,
        'il', x.caricato_il) order by x.caricato_il desc), '[]'::jsonb)
        from public.dipendenti_documenti x where x.dipendente_id = il_dipendente);
end;
$$;

create or replace function public.dipendente_documento_aggiungi(il_dipendente uuid, il_titolo text, il_percorso text, il_nome text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare r uuid;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if coalesce(btrim(il_titolo), '') = '' or coalesce(btrim(il_percorso), '') = '' or coalesce(btrim(il_nome), '') = '' then
        raise exception 'Mancano titolo o file' using errcode = '22023';
    end if;
    if split_part(il_percorso, '/', 1) <> il_dipendente::text then raise exception 'File nella cartella sbagliata' using errcode = '22023'; end if;
    insert into public.dipendenti_documenti (dipendente_id, titolo, percorso, nome_file, caricato_da)
    values (il_dipendente, btrim(il_titolo), il_percorso, il_nome, public.mia_persona()) returning id into r;
    return r;
end;
$$;

create or replace function public.dipendente_documento_togli(l_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare p text;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    delete from public.dipendenti_documenti where id = l_id returning percorso into p;
    if p is not null then delete from storage.objects where bucket_id = 'personale' and name = p; end if;
end;
$$;

do $$
declare f text;
begin
    foreach f in array array['dipendente_documenti_elenco(uuid)', 'dipendente_documento_aggiungi(uuid, text, text, text)', 'dipendente_documento_togli(uuid)'] loop
        execute format('revoke all on function public.%s from public, anon', f);
        execute format('grant execute on function public.%s to authenticated', f);
    end loop;
end $$;
