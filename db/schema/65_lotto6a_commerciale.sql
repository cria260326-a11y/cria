-- CRIA — 65: il commerciale vede i suoi clienti e le sue provvigioni; l'admin imposta i compensi
-- • compensi_commerciali: per ogni commerciale uno stipendio mensile (facoltativo) e le regole di provvigione
--   per prodotto: {"P1": {"tipo": "percentuale", "valore": 2}, "P2": {"tipo": "fisso", "valore": 100}}.
--   Percentuale = % di quanto CRIA incassa con la vendita; fisso = importo per vendita. Si possono avere entrambi.
-- • Ogni vendita con un commerciale fa maturare da sola la provvigione secondo queste regole.
-- • assegna_commerciale: l'admin assegna o corregge un cliente a mano, scrivendo il motivo.
-- • commerciale_riepilogo: il commerciale legge solo i suoi clienti, contratti e provvigioni.
-- Si può rieseguire.

create table if not exists public.compensi_commerciali (
    commerciale_id  uuid primary key references public.persone (id) on delete cascade,
    stipendio_mensile numeric(10, 2) check (stipendio_mensile is null or stipendio_mensile >= 0),
    regole          jsonb not null default '{}'::jsonb,
    aggiornato_il   timestamptz not null default now(),
    aggiornato_da   uuid references public.persone (id) on delete set null
);
alter table public.compensi_commerciali enable row level security;
-- Nessun accesso diretto: si passa dalle funzioni.

create or replace function public.persona_da_riferimento(il_riferimento text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
    select id from public.persone where codice_demo = il_riferimento or id::text = il_riferimento or lower(email) = lower(il_riferimento) limit 1;
$$;
revoke all on function public.persona_da_riferimento(text) from public, anon, authenticated;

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
    if not public.e_admin() then
        raise exception 'I compensi li imposta solo l’amministratore' using errcode = '42501';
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
    select case when public.e_admin() then (
        select coalesce(jsonb_agg(jsonb_build_object(
            'id', coalesce(p.codice_demo, p.id::text),
            'nome', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '') || coalesce(p.ragione_sociale, '')),
            'codice', (select c.codice from public.codici_referente c where c.commerciale_id = p.id order by c.creato_il limit 1),
            'stipendio', cc.stipendio_mensile,
            'regole', coalesce(cc.regole, '{}'::jsonb),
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
    if not public.e_admin() then
        raise exception 'Il cliente lo assegna solo l’amministratore' using errcode = '42501';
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

-- La provvigione matura da sola alla vendita, secondo le regole del commerciale.
create or replace function public.matura_provvigione()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    regola jsonb;
    importo numeric;
begin
    if new.commerciale_id is null or new.prodotto is null then return new; end if;
    select regole -> new.prodotto into regola from public.compensi_commerciali where commerciale_id = new.commerciale_id;
    if regola is null then return new; end if;
    importo := case regola ->> 'tipo'
        when 'percentuale' then round(coalesce(new.incassato, 0) * (regola ->> 'valore')::numeric / 100, 2)
        when 'fisso' then (regola ->> 'valore')::numeric
        else 0 end;
    if importo > 0 then
        insert into public.provvigioni (commerciale_id, vendita_id, aliquota, importo, stato, maturata_il)
        values (new.commerciale_id, new.id,
                case when regola ->> 'tipo' = 'percentuale' then (regola ->> 'valore')::numeric end,
                importo, 'maturata', new.data);
    end if;
    return new;
end;
$$;
drop trigger if exists vendite_provvigione on public.vendite;
create trigger vendite_provvigione after insert on public.vendite
    for each row execute function public.matura_provvigione();

create or replace function public.commerciale_riepilogo()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    io uuid := public.mia_persona();
    esito jsonb;
begin
    if io is null or not exists (select 1 from public.ruoli where persona_id = io and ruolo = 'commerciale') then
        return null;
    end if;
    with miei as (
        select distinct persona_id from (
            select persona_id from public.pratiche where commerciale_id = io
            union all select persona_id from public.vendite where commerciale_id = io) x
        where persona_id is not null
    ),
    nomi as (
        select p.id, coalesce(nullif(trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')), ''), p.ragione_sociale, '—') as nome, p.email
        from public.persone p where p.id in (select persona_id from miei)
    ),
    contr as (
        select c.*, po.persona_id as cliente_id
        from public.contratti c
        join public.posizioni po on po.contratto_id = c.id and po.verso = 'locatore' and po.al is null
        where po.persona_id in (select persona_id from miei)
    ),
    aperte as (
        select x.contratto_id, count(*) n from public.contestazioni x
        where x.stato in ('aperta', 'in_verifica', 'documentazione_richiesta') group by x.contratto_id
    )
    select jsonb_build_object(
        'utente', (select jsonb_build_object(
                      'nome', coalesce(p.nome, ''), 'cognome', coalesce(p.cognome, ''),
                      'codice', (select c.codice from public.codici_referente c where c.commerciale_id = p.id order by c.creato_il limit 1))
                   from public.persone p where p.id = io),
        'clienti', (select coalesce(jsonb_agg(jsonb_build_object(
                'id', n.id::text, 'nome', n.nome, 'email', coalesce(n.email, ''),
                'dataAcquisizione', (select min(d) from (
                        select min(v.data) d from public.vendite v where v.persona_id = n.id and v.commerciale_id = io
                        union all select min(pr.aperta_il::date) from public.pratiche pr where pr.persona_id = n.id and pr.commerciale_id = io) y),
                'stato', 'attivo',
                'contratti', (select count(*) from contr where contr.cliente_id = n.id),
                'prodotto', (select v.prodotto from public.vendite v where v.persona_id = n.id and v.commerciale_id = io and v.prodotto is not null order by v.data desc limit 1),
                'provvigioneTotale', (select coalesce(sum(pv.importo), 0) from public.provvigioni pv join public.vendite v on v.id = pv.vendita_id
                                       where pv.commerciale_id = io and v.persona_id = n.id),
                'contestazioni', (select coalesce(sum(a.n), 0) from aperte a join contr on contr.id = a.contratto_id where contr.cliente_id = n.id)
            ) order by n.nome), '[]'::jsonb) from nomi n),
        'contratti', (select coalesce(jsonb_agg(jsonb_build_object(
                'id', c.id::text,
                'immobile', trim(i.indirizzo || coalesce(' ' || i.civico, '') || ', ' || i.citta),
                'cliente', (select nome from nomi where nomi.id = c.cliente_id), 'clienteId', c.cliente_id::text,
                'prodotto', c.prodotto, 'canone', c.canone,
                'dataAttivazione', coalesce(c.attivo_dal, c.data_inizio), 'dataScadenza', c.data_fine,
                'stato', case
                    when exists (select 1 from public.canoni_mese cm where cm.contratto_id = c.id
                                  and cm.stato in ('insoluto', 'segnalato_non_pagato') and cm.mese >= to_char(current_date - interval '3 months', 'YYYY-MM')) then 'rosso'
                    when coalesce((select n from aperte where contratto_id = c.id), 0) > 0 then 'giallo'
                    else 'verde' end,
                'contestazioni', coalesce((select n from aperte where contratto_id = c.id), 0),
                'provvigione', (select coalesce(sum(pv.importo), 0) from public.provvigioni pv join public.vendite v on v.id = pv.vendita_id
                                 where pv.commerciale_id = io and v.contratto_id = c.id)
            ) order by coalesce(c.attivo_dal, c.data_inizio) desc), '[]'::jsonb)
            from contr c join public.immobili i on i.id = c.immobile_id),
        'provvigioni', (select coalesce(jsonb_agg(jsonb_build_object(
                'id', pv.id::text, 'data', pv.maturata_il,
                'motivo', case when v.tipo = 'rinnovo' then 'Rinnovo ' else 'Vendita ' end || coalesce(pr.nome, v.prodotto, ''),
                'cliente', coalesce((select nome from nomi where nomi.id = v.persona_id), '—'), 'clienteId', v.persona_id::text,
                'importo', pv.importo,
                'stato', case when pv.stato = 'pagata' then 'pagato' else 'maturato' end,
                'dataPagamento', pv.pagata_il
            ) order by pv.maturata_il desc), '[]'::jsonb)
            from public.provvigioni pv
            left join public.vendite v on v.id = pv.vendita_id
            left join public.prodotti pr on pr.codice = v.prodotto
            where pv.commerciale_id = io),
        'andamento', (select coalesce(jsonb_agg(jsonb_build_object('mese', m.mese, 'valore', coalesce(s.tot, 0)) order by m.mese), '[]'::jsonb)
            from (select to_char(date_trunc('month', current_date) - (g || ' months')::interval, 'YYYY-MM') mese from generate_series(0, 4) g) m
            left join (select to_char(maturata_il, 'YYYY-MM') mese, sum(importo) tot from public.provvigioni where commerciale_id = io group by 1) s on s.mese = m.mese)
    ) into esito;
    return esito;
end;
$$;

revoke all on function public.imposta_compenso_commerciale(text, numeric, jsonb) from public, anon;
revoke all on function public.compensi_commerciali_elenco() from public, anon;
revoke all on function public.assegna_commerciale(text, text, text) from public, anon;
revoke all on function public.commerciale_riepilogo() from public, anon;
revoke all on function public.matura_provvigione() from public, anon, authenticated;
grant execute on function public.imposta_compenso_commerciale(text, numeric, jsonb) to authenticated;
grant execute on function public.compensi_commerciali_elenco() to authenticated;
grant execute on function public.assegna_commerciale(text, text, text) to authenticated;
grant execute on function public.commerciale_riepilogo() to authenticated;
