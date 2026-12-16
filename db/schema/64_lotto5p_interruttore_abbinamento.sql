-- CRIA — 64: l'interruttore «abbinamento senza conferma» lo cambia solo l'admin
-- La lettura è già aperta agli interni (policy su impostazioni). Si può rieseguire.

create or replace function public.imposta_abbinamento_senza_conferma(attivo boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    if not public.e_admin() then
        raise exception 'L’interruttore lo cambia solo l’amministratore' using errcode = '42501';
    end if;
    insert into public.impostazioni (chiave, valore, aggiornato_da, aggiornato_il)
    values ('abbinamento_senza_conferma', to_jsonb(coalesce(attivo, false)), public.mia_persona(), now())
    on conflict (chiave) do update set valore = excluded.valore, aggiornato_da = excluded.aggiornato_da, aggiornato_il = now();
end;
$$;

revoke all on function public.imposta_abbinamento_senza_conferma(boolean) from public, anon;
grant execute on function public.imposta_abbinamento_senza_conferma(boolean) to authenticated;
