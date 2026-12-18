-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║  CRIA — 88_nomi_avvocati.sql (fasi I e I2: nomi di avvocati e personale) ║
-- ║  Fase I. Si può rieseguire.                                              ║
-- ╚══════════════════════════════════════════════════════════════════════════╝
--
-- Il nome dell'avvocato affidatario di una pratica deve leggersi in ogni punto
-- della scheda (in cima, cronologia, «Chi se ne occupa»), per chiunque lavori
-- la pratica dentro CRIA. L'elenco completo degli avvocati (avvocati_elenco,
-- file 86) resta all'ufficio legale, che li sceglie: un gestore pratiche con la
-- sola istruttoria non lo può chiamare e vedeva «—».
-- Qui una lettura minima per il personale interno: per ogni avvocato solo il
-- nome e i tre identificativi con cui può comparire in dati.passaggiLegale
-- (codice_demo / id_con_account, id della persona, id dell'account).
-- Nessun altro dato personale (email, telefono, codice fiscale).

-- Pre-check: quello che serve deve esserci già (file 20, 38, 40).
do $$
begin
    if to_regprocedure('public.e_interno()') is null
       or to_regprocedure('public.e_avvocato()') is null
       or to_regprocedure('public.id_con_account(public.persone)') is null
       or to_regclass('public.ruoli') is null then
        raise exception '88: mancano e_interno(), e_avvocato(), id_con_account(persone) o la tabella ruoli: applica prima i file 20-87';
    end if;
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = 'persone' and column_name = 'utente_id') then
        raise exception '88: manca persone.utente_id';
    end if;
end $$;

create or replace function public.avvocati_nomi()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
    if not (public.e_interno() or public.e_avvocato()) then
        raise exception 'Non autorizzato' using errcode = '42501';
    end if;
    return (select coalesce(jsonb_agg(jsonb_build_object(
                'id', p.id::text,
                'codice', coalesce(public.id_con_account(p), p.id::text),
                'utente', p.utente_id::text,
                'nome', trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, ''))) order by p.cognome, p.nome), '[]'::jsonb)
      from public.persone p
     where exists (select 1 from public.ruoli r where r.persona_id = p.id and r.ruolo = 'avvocato'));
end;
$$;
revoke all on function public.avvocati_nomi() from public, anon;
grant execute on function public.avvocati_nomi() to authenticated;

-- ═════════════════════════════════════════════════════════════════════════════
-- Fase I2. I nomi del personale interno (e dell'admin), per chi lavora dentro
-- CRIA. Decisione del titolare: in «Chi se ne occupa → Legale, se il rientro
-- non è rispettato» vanno le persone vere con funzione resp_legale (tutte, se
-- sono più d'una), e il gestore titolare, chi ha deciso, chi ha proposto…
-- vanno col nome vero, non con quelli dei dati di prova.
-- Solo nome, cognome, identificativi (codice = id_con_account, id della
-- persona, id dell'account) e funzioni interne. Niente email, telefono o altro.
-- ═════════════════════════════════════════════════════════════════════════════
create or replace function public.personale_nomi()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
    if not public.e_interno() then
        raise exception 'Non autorizzato' using errcode = '42501';
    end if;
    return (select coalesce(jsonb_agg(jsonb_build_object(
                'id', p.id::text,
                'codice', coalesce(public.id_con_account(p), p.id::text),
                'utente', p.utente_id::text,
                'nome', coalesce(p.nome, ''),
                'cognome', coalesce(p.cognome, ''),
                'funzioni', coalesce((select jsonb_agg(distinct r.funzione order by r.funzione) from public.ruoli r
                                       where r.persona_id = p.id and r.ruolo = 'interno' and r.funzione is not null), '[]'::jsonb),
                'admin', exists (select 1 from public.ruoli r where r.persona_id = p.id and r.ruolo = 'admin')
            ) order by p.cognome, p.nome), '[]'::jsonb)
      from public.persone p
     where exists (select 1 from public.ruoli r where r.persona_id = p.id and r.ruolo in ('interno', 'admin')));
end;
$$;
revoke all on function public.personale_nomi() from public, anon;
grant execute on function public.personale_nomi() to authenticated;
