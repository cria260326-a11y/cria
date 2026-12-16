-- ═════════════════════════════════════════════════════════════════════════════
-- Lotto 6b-2 bis — il cliente dell'agenzia segue la procedura normale.
-- L'agenzia inserisce i dati del cliente come all'iscrizione; il cliente si
-- iscrive con la stessa email (l'account si aggancia da solo), carica il
-- documento, sceglie il prodotto e paga. Il contratto nasce con l'acquisto:
-- se il cliente è dell'agenzia, gli viene attribuito, con il suo token.
-- ═════════════════════════════════════════════════════════════════════════════

drop function if exists public.agenzia_registra(text, text, text, text, text, numeric, boolean);

create or replace function public.agenzia_registra_cliente(il_tipo text, il_nome text, il_cognome text,
                                                           la_ragione text, la_piva text, la_email text, il_telefono text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
    a uuid := public.mia_agenzia_id();
    mail text := lower(nullif(trim(la_email), ''));
    p uuid; gia record;
    giuridica boolean := il_tipo = 'giuridica';
begin
    if a is null then raise exception 'Area riservata alle agenzie convenzionate' using errcode = '42501'; end if;
    if mail is null then raise exception 'Serve l’email del cliente' using errcode = '22023'; end if;
    if giuridica then
        if coalesce(trim(la_ragione), '') = '' then raise exception 'Scrivi la ragione sociale' using errcode = '22023'; end if;
    elsif coalesce(trim(il_nome), '') = '' or coalesce(trim(il_cognome), '') = '' then
        raise exception 'Scrivi nome e cognome del cliente' using errcode = '22023';
    end if;
    select id, utente_id into gia from public.persone where lower(email) = mail;
    if found then
        if gia.utente_id is not null then raise exception 'Cliente già iscritto a CRIA' using errcode = '22023'; end if;
        p := gia.id;
    else
        insert into public.persone (tipo, nome, cognome, ragione_sociale, partita_iva, email, telefono)
        values (case when giuridica then 'giuridica' else 'fisica' end,
                case when giuridica then null else trim(il_nome) end,
                case when giuridica then null else trim(il_cognome) end,
                case when giuridica then trim(la_ragione) end,
                case when giuridica then nullif(regexp_replace(coalesce(la_piva, ''), '\s', '', 'g'), '') end,
                mail, nullif(trim(il_telefono), ''))
        returning id into p;
    end if;
    insert into public.agenzie_clienti (agenzia_id, persona_id) values (a, p) on conflict do nothing;
    return p;
end;
$$;
revoke all on function public.agenzia_registra_cliente(text, text, text, text, text, text, text) from public, anon;
grant execute on function public.agenzia_registra_cliente(text, text, text, text, text, text, text) to authenticated;

-- Il contratto del cliente dell'agenzia: attribuzione e token alla nascita.
create or replace function public.vendita_da_agenzia()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare a uuid;
begin
    if new.agenzia_id is null and new.persona_id is not null then
        select c.agenzia_id into a from public.agenzie_clienti c
          join public.agenzie g on g.id = c.agenzia_id and g.stato = 'attiva'
         where c.persona_id = new.persona_id order by c.creato_il limit 1;
        if a is not null then new.agenzia_id := a; new.canale := 'agenzia'; end if;
    end if;
    if new.agenzia_id is not null and new.token is null then
        new.token := 'CRIA-' || upper(substr(md5(random()::text || clock_timestamp()::text || new.id::text), 1, 10));
    end if;
    return new;
end;
$$;
drop trigger if exists vendite_da_agenzia on public.vendite;
create trigger vendite_da_agenzia before insert on public.vendite
    for each row execute function public.vendita_da_agenzia();
revoke all on function public.vendita_da_agenzia() from public, anon, authenticated;

create or replace function public.vendita_catena_nascita()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
    if new.token is not null then
        insert into public.catena_contratti (vendita_id, token, evento) values (new.id, new.token, 'inserito'), (new.id, new.token, 'preso_in_carico');
    end if;
    return new;
end;
$$;
drop trigger if exists vendite_catena_nascita on public.vendite;
create trigger vendite_catena_nascita after insert on public.vendite
    for each row execute function public.vendita_catena_nascita();
revoke all on function public.vendita_catena_nascita() from public, anon, authenticated;
