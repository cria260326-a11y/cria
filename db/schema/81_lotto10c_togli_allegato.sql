-- Lotto 10c — «togli» un allegato del dipendente.
-- Supabase non permette di cancellare i file con SQL: la funzione toglie solo la riga
-- e restituisce il percorso; il file lo toglie il sito dall'archivio «personale».
drop function if exists public.dipendente_documento_togli(uuid);
create function public.dipendente_documento_togli(l_id uuid)
returns text language plpgsql security definer set search_path = ''
as $$
declare p text;
begin
    if not public.e_paghe() then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    delete from public.dipendenti_documenti where id = l_id returning percorso into p;
    return p;
end;
$$;
revoke all on function public.dipendente_documento_togli(uuid) from public, anon;
grant execute on function public.dipendente_documento_togli(uuid) to authenticated;
