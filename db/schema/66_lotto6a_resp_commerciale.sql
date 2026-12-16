-- CRIA — 66: nuova funzione interna «Responsabile Commerciale» (chiave: resp_commerciale)
-- Imposta i compensi dei commerciali, assegna i clienti (con motivo) e vede tutto il team in sola lettura.
-- Si può eseguire più volte.

do $$
declare nome_vincolo text;
begin
    for nome_vincolo in
        select c.conname from pg_constraint c
         where c.conrelid = 'public.ruoli'::regclass and c.contype = 'c'
           and pg_get_constraintdef(c.oid) ilike '%funzione%in%'
    loop
        execute format('alter table public.ruoli drop constraint %I', nome_vincolo);
    end loop;
    alter table public.ruoli add constraint ruoli_funzione_check check (funzione is null or funzione in (
        'responsabile_operativo', 'istruttoria', 'incassi', 'assistenza', 'archivio', 'gestore_pratica', 'indennizzi',
        'tesoreria', 'resp_amministrativo', 'resp_legale', 'resp_prodotto', 'resp_commerciale', 'direzione', 'dpo', 'marketing', 'it'));

    for nome_vincolo in
        select c.conname from pg_constraint c
         where c.conrelid = 'public.visibilita_regole'::regclass and c.contype = 'c'
           and pg_get_constraintdef(c.oid) ilike '%funzione%in%'
    loop
        execute format('alter table public.visibilita_regole drop constraint %I', nome_vincolo);
    end loop;
    alter table public.visibilita_regole add constraint visibilita_regole_funzione_check check (funzione in (
        'responsabile_operativo', 'istruttoria', 'incassi', 'assistenza', 'archivio', 'gestore_pratica', 'indennizzi',
        'tesoreria', 'resp_amministrativo', 'resp_legale', 'resp_prodotto', 'resp_commerciale', 'direzione', 'dpo', 'marketing', 'it'));
end $$;

-- Dei dati dei clienti e delle pratiche non vede niente: il team lo legge dalle funzioni dei compensi.
insert into public.visibilita_regole (dato, funzione, livello) values
    ('pratiche', 'resp_commerciale', 'nessuno'), ('documenti', 'resp_commerciale', 'nessuno')
on conflict (dato, funzione) do nothing;

create or replace function public.imposta_compenso_commerciale(il_commerciale text, lo_stipendio numeric, le_regole jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    chi uuid := public.persona_da_riferimento(il_commerciale);
    k text;
    r jsonb;
begin
    if not (public.e_admin() or public.ha_funzione('resp_commerciale')) then
        raise exception 'I compensi li imposta solo l’amministratore o il Responsabile Commerciale' using errcode = '42501';
    end if;
    if chi is null or not exists (select 1 from public.ruoli where persona_id = chi and ruolo = 'commerciale') then
        raise exception 'Commerciale non trovato' using errcode = 'P0002';
    end if;
    if lo_stipendio is not null and lo_stipendio < 0 then
        raise exception 'Stipendio non valido' using errcode = '22023';
    end if;
    for k, r in select * from jsonb_each(coalesce(le_regole, '{}'::jsonb)) loop
        if r ->> 'tipo' not in ('percentuale', 'fisso') or coalesce((r ->> 'valore')::numeric, -1) < 0
           or (r ->> 'tipo' = 'percentuale' and (r ->> 'valore')::numeric > 100) then
            raise exception 'Regola non valida per %', k using errcode = '22023';
        end if;
    end loop;
    insert into public.compensi_commerciali (commerciale_id, stipendio_mensile, regole, aggiornato_da)
    values (chi, lo_stipendio, coalesce(le_regole, '{}'::jsonb), public.mia_persona())
    on conflict (commerciale_id) do update
       set stipendio_mensile = excluded.stipendio_mensile, regole = excluded.regole,
           aggiornato_da = excluded.aggiornato_da, aggiornato_il = now();
end;
$$;

create or replace function public.compensi_commerciali_elenco()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select case when (public.e_admin() or public.ha_funzione('resp_commerciale')) then (
        select coalesce(jsonb_agg(jsonb_build_object(
            'id', coalesce(p.codice_demo, p.id::text),
            'nome', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '') || coalesce(p.ragione_sociale, '')),
            'codice', (select c.codice from public.codici_referente c where c.commerciale_id = p.id order by c.creato_il limit 1),
            'stipendio', cc.stipendio_mensile,
            'regole', coalesce(cc.regole, '{}'::jsonb),
            'maturate', (select coalesce(sum(importo), 0) from public.provvigioni where commerciale_id = p.id and stato <> 'pagata'),
            'pagate', (select coalesce(sum(importo), 0) from public.provvigioni where commerciale_id = p.id and stato = 'pagata'),
            'clienti', (select count(distinct x.persona_id) from (
                            select persona_id from public.pratiche where commerciale_id = p.id
                            union all select persona_id from public.vendite where commerciale_id = p.id) x
                         where x.persona_id is not null)
        ) order by p.cognome, p.nome), '[]'::jsonb)
        from public.persone p
        join public.ruoli r on r.persona_id = p.id and r.ruolo = 'commerciale'
        left join public.compensi_commerciali cc on cc.commerciale_id = p.id
    ) else '[]'::jsonb end;
$$;

create or replace function public.assegna_commerciale(il_cliente text, il_commerciale text, il_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    cliente uuid := public.persona_da_riferimento(il_cliente);
    chi uuid := public.persona_da_riferimento(il_commerciale);
begin
    if not (public.e_admin() or public.ha_funzione('resp_commerciale')) then
        raise exception 'Il cliente lo assegna solo l’amministratore o il Responsabile Commerciale' using errcode = '42501';
    end if;
    if coalesce(trim(il_motivo), '') = '' then
        raise exception 'Scrivi il motivo' using errcode = '22023';
    end if;
    if cliente is null then raise exception 'Cliente non trovato' using errcode = 'P0002'; end if;
    if chi is null or not exists (select 1 from public.ruoli where persona_id = chi and ruolo = 'commerciale') then
        raise exception 'Commerciale non trovato' using errcode = 'P0002';
    end if;
    update public.pratiche set commerciale_id = chi where persona_id = cliente and commerciale_id is distinct from chi;
    update public.vendite set commerciale_id = chi where persona_id = cliente and commerciale_id is distinct from chi;
    update public.assegnazioni set al = now()
     where entita_tipo = 'persona' and entita_id = cliente and tipo = 'referente' and al is null;
    insert into public.assegnazioni (entita_tipo, entita_id, persona_id, tipo, assegnata_da, motivo)
    values ('persona', cliente, chi, 'referente', public.mia_persona(), trim(il_motivo));
end;
$$;

revoke all on function public.imposta_compenso_commerciale(text, numeric, jsonb) from public, anon;
revoke all on function public.compensi_commerciali_elenco() from public, anon;
revoke all on function public.assegna_commerciale(text, text, text) from public, anon;
grant execute on function public.imposta_compenso_commerciale(text, numeric, jsonb) to authenticated;
grant execute on function public.compensi_commerciali_elenco() to authenticated;
grant execute on function public.assegna_commerciale(text, text, text) to authenticated;
