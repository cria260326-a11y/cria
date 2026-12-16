-- CRIA — 72: dashboard avvocato sui dati veri.
-- Compensi (importo per caso impostabile, regola di maturazione ancora aperta: li registra l'amministrazione),
-- accordi di rientro in sola lettura, supervisione richiesta dal credit manager. Si può rieseguire.

insert into public.impostazioni (chiave, valore) values ('compenso_avvocato', '{"importo": 3000}'::jsonb) on conflict (chiave) do nothing;

create table if not exists public.supervisioni_avvocato (
    id            uuid primary key default gen_random_uuid(),
    morosita_id   uuid not null references public.pratiche_morosita (id) on delete cascade,
    richiesta_da  uuid references public.persone (id) on delete set null,
    avvocato_id   uuid references public.persone (id) on delete set null,
    nota          text,
    richiesta_il  timestamptz not null default now(),
    parere        text,
    parere_il     timestamptz
);
create index if not exists supervisioni_avv_idx on public.supervisioni_avvocato (avvocato_id, parere_il);
alter table public.supervisioni_avvocato enable row level security;

create or replace function public.compenso_avvocato_importo()
returns numeric language sql stable security definer set search_path = ''
as $$ select coalesce((select (valore ->> 'importo')::numeric from public.impostazioni where chiave = 'compenso_avvocato'), 0) $$;

create or replace function public.imposta_compenso_avvocato(l_importo numeric)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if not (public.e_admin() or public.ha_funzione('resp_amministrativo')) then raise exception 'Non autorizzato' using errcode = '42501'; end if;
    if l_importo is null or l_importo < 0 then raise exception 'Importo non valido' using errcode = '22023'; end if;
    insert into public.impostazioni (chiave, valore, aggiornato_da, aggiornato_il)
    values ('compenso_avvocato', jsonb_build_object('importo', l_importo), public.mia_persona(), now())
    on conflict (chiave) do update set valore = excluded.valore, aggiornato_da = excluded.aggiornato_da, aggiornato_il = excluded.aggiornato_il;
end;
$$;

-- L'amministrazione registra il compenso di un caso (importo di default dall'impostazione).
create or replace function public.registra_compenso_avvocato(la_morosita uuid, l_importo numeric default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare m public.pratiche_morosita; ultima jsonb; avv uuid; v uuid;
begin
    if not (public.e_admin() or public.ha_funzione('resp_amministrativo') or public.ha_funzione('incassi')) then
        raise exception 'Non autorizzato' using errcode = '42501';
    end if;
    select * into m from public.pratiche_morosita where id = la_morosita;
    if m.id is null then raise exception 'Pratica non trovata' using errcode = 'P0002'; end if;
    ultima := (m.dati -> 'passaggiLegale') -> (jsonb_array_length(coalesce(m.dati -> 'passaggiLegale', '[]'::jsonb)) - 1);
    select p.id into avv from public.persone p where public.id_con_account(p) = ultima ->> 'avvocatoId';
    if avv is null then raise exception 'La pratica non è affidata a un avvocato' using errcode = '22023'; end if;
    if exists (select 1 from public.compensi_avvocato where morosita_id = la_morosita) then
        raise exception 'Compenso già registrato' using errcode = '23505';
    end if;
    insert into public.compensi_avvocato (avvocato_id, morosita_id, riferimento, importo)
    values (avv, la_morosita, m.codice, coalesce(l_importo, public.compenso_avvocato_importo())) returning id into v;
    return v;
end;
$$;

-- Casi affidati a un avvocato, con il compenso (per l'amministrazione).
create or replace function public.compensi_avvocati_elenco()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    if not (public.e_admin() or public.ha_funzione('resp_amministrativo') or public.ha_funzione('incassi')) then
        raise exception 'Non autorizzato' using errcode = '42501';
    end if;
    return jsonb_build_object('importo', public.compenso_avvocato_importo(), 'casi', coalesce((
        select jsonb_agg(jsonb_build_object('id', m.id::text, 'codice', m.codice, 'stato', m.stato, 'esito', m.esito,
            'avvocato', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p
                          where public.id_con_account(p) = ((m.dati -> 'passaggiLegale') -> (jsonb_array_length(m.dati -> 'passaggiLegale') - 1)) ->> 'avvocatoId'),
            'compenso', (select jsonb_build_object('importo', c.importo, 'stato', c.stato) from public.compensi_avvocato c where c.morosita_id = m.id limit 1)
        ) order by m.aperta_il desc)
        from public.pratiche_morosita m
        where jsonb_array_length(coalesce(m.dati -> 'passaggiLegale', '[]'::jsonb)) > 0
          and ((m.dati -> 'passaggiLegale') -> (jsonb_array_length(m.dati -> 'passaggiLegale') - 1)) ->> 'avvocatoId' is not null), '[]'::jsonb));
end;
$$;

create or replace function public.avvocato_compensi()
returns jsonb language sql stable security definer set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object('id', c.id::text, 'riferimento', c.riferimento, 'importo', c.importo,
        'stato', c.stato, 'maturato', c.maturato_il, 'pagato', c.pagato_il) order by c.maturato_il desc), '[]'::jsonb)
    from public.compensi_avvocato c where c.avvocato_id = public.mia_persona();
$$;

-- Accordi di rientro delle pratiche affidate a me: sola lettura.
create or replace function public.avvocato_accordi()
returns jsonb language sql stable security definer set search_path = ''
as $$
    select coalesce(jsonb_agg(jsonb_build_object('id', a.id::text, 'pratica', m.codice, 'stato', a.stato, 'rate', a.n_rate,
        'importo', a.importo_totale, 'primaScadenza', a.prima_scadenza, 'approvatoIl', a.approvato_il) order by a.proposto_il desc), '[]'::jsonb)
    from public.piani_rientro a join public.pratiche_morosita m on m.id = a.morosita_id
    where ((m.dati -> 'passaggiLegale') -> (jsonb_array_length(coalesce(m.dati -> 'passaggiLegale', '[]'::jsonb)) - 1)) ->> 'avvocatoId'
          = (select public.id_con_account(p) from public.persone p where p.id = public.mia_persona());
$$;

create or replace function public.avvocato_riepilogo()
returns jsonb language sql stable security definer set search_path = ''
as $$
    with io as (select public.id_con_account(p) as ext from public.persone p where p.id = public.mia_persona()),
    mie as (
        select m.* from public.pratiche_morosita m, io
        where ((m.dati -> 'passaggiLegale') -> (jsonb_array_length(coalesce(m.dati -> 'passaggiLegale', '[]'::jsonb)) - 1)) ->> 'avvocatoId' = io.ext)
    select jsonb_build_object(
        'sfrattiAperti', (select count(*) from mie where chiusa_il is null),
        'sfrattiChiusi', (select count(*) from mie where chiusa_il is not null),
        'compensiMaturati', (select coalesce(sum(importo), 0) from public.compensi_avvocato where avvocato_id = public.mia_persona() and stato <> 'pagato'),
        'compensiPagati', (select coalesce(sum(importo), 0) from public.compensi_avvocato where avvocato_id = public.mia_persona() and stato = 'pagato'),
        'supervisioniAperte', (select count(*) from public.supervisioni_avvocato where avvocato_id = public.mia_persona() and parere_il is null));
$$;

-- Il credit manager chiede la supervisione dell'avvocato su una pratica.
create or replace function public.chiedi_supervisione_avvocato(la_morosita uuid, la_nota text default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare avv uuid; v uuid;
begin
    if not (public.e_admin() or public.ha_funzione('gestore_pratica')) then raise exception 'Lo chiede il credit manager' using errcode = '42501'; end if;
    if not exists (select 1 from public.pratiche_morosita where id = la_morosita and chiusa_il is null) then
        raise exception 'Pratica non trovata o chiusa' using errcode = 'P0002';
    end if;
    if exists (select 1 from public.supervisioni_avvocato where morosita_id = la_morosita and parere_il is null) then
        raise exception 'Supervisione già richiesta' using errcode = '23505';
    end if;
    select r.persona_id into avv from public.ruoli r where r.ruolo = 'avvocato' order by r.persona_id limit 1;
    insert into public.supervisioni_avvocato (morosita_id, richiesta_da, avvocato_id, nota)
    values (la_morosita, public.mia_persona(), avv, nullif(trim(la_nota), '')) returning id into v;
    return v;
end;
$$;

create or replace function public.avvocato_supervisioni()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
    return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id::text, 'pratica', m.codice, 'importo', m.importo, 'mesi', m.mesi_scoperti,
        'stato', m.stato, 'nota', s.nota, 'richiesta', s.richiesta_il, 'parere', s.parere, 'parereIl', s.parere_il,
        'richiestaDa', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = s.richiesta_da)
    ) order by s.richiesta_il desc), '[]'::jsonb)
    from public.supervisioni_avvocato s join public.pratiche_morosita m on m.id = s.morosita_id
    where s.avvocato_id = public.mia_persona() or s.richiesta_da = public.mia_persona() or public.e_admin());
end;
$$;

create or replace function public.avvocato_parere(la_supervisione uuid, il_parere text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
    if coalesce(trim(il_parere), '') = '' then raise exception 'Scrivi il parere' using errcode = '22023'; end if;
    update public.supervisioni_avvocato set parere = trim(il_parere), parere_il = now()
     where id = la_supervisione and parere_il is null and (avvocato_id = public.mia_persona() or public.e_admin());
    if not found then raise exception 'Supervisione non trovata' using errcode = 'P0002'; end if;
end;
$$;

revoke all on function public.imposta_compenso_avvocato(numeric) from public, anon;
revoke all on function public.registra_compenso_avvocato(uuid, numeric) from public, anon;
revoke all on function public.compensi_avvocati_elenco() from public, anon;
revoke all on function public.avvocato_compensi() from public, anon;
revoke all on function public.avvocato_accordi() from public, anon;
revoke all on function public.avvocato_riepilogo() from public, anon;
revoke all on function public.chiedi_supervisione_avvocato(uuid, text) from public, anon;
revoke all on function public.avvocato_supervisioni() from public, anon;
revoke all on function public.avvocato_parere(uuid, text) from public, anon;
revoke all on function public.compenso_avvocato_importo() from public, anon, authenticated;
grant execute on function public.imposta_compenso_avvocato(numeric) to authenticated;
grant execute on function public.registra_compenso_avvocato(uuid, numeric) to authenticated;
grant execute on function public.compensi_avvocati_elenco() to authenticated;
grant execute on function public.avvocato_compensi() to authenticated;
grant execute on function public.avvocato_accordi() to authenticated;
grant execute on function public.avvocato_riepilogo() to authenticated;
grant execute on function public.chiedi_supervisione_avvocato(uuid, text) to authenticated;
grant execute on function public.avvocato_supervisioni() to authenticated;
grant execute on function public.avvocato_parere(uuid, text) to authenticated;
