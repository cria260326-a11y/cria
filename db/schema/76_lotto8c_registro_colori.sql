-- CRIA — 76 · Lotto 8c: il registro delle correzioni al colore della pratica.
-- Il colore si calcola da solo. Il gestore pratiche e il credit manager possono correggerlo (un errore di lettura, per esempio),
-- ma ogni correzione resta nel registro con chi l'ha fatta, quando, il colore prima e dopo e un motivo obbligatorio.
-- La correzione vale finché il sistema non cambia da solo il colore. Non tocca il semaforo dell'inquilino.
-- Il registro lo leggono Amministrazione e Responsabile Clienti. Si può rieseguire.

create table if not exists public.correzioni_colore_pratica (
    id              uuid primary key default gen_random_uuid(),
    morosita_id     uuid not null references public.pratiche_morosita (id) on delete cascade,
    corretto_da     uuid not null references public.persone (id),
    corretto_il     timestamptz not null default now(),
    da_colore       text not null check (da_colore in ('verde', 'giallo', 'rosso')),
    a_colore        text not null check (a_colore in ('verde', 'giallo', 'rosso')),
    auto_al_momento text not null check (auto_al_momento in ('verde', 'giallo', 'rosso')),
    motivo          text not null check (length(btrim(motivo)) >= 5),
    check (da_colore <> a_colore)
);
create index if not exists correzioni_colore_morosita_idx on public.correzioni_colore_pratica (morosita_id, corretto_il desc);
alter table public.correzioni_colore_pratica enable row level security;
-- Nessuna policy: si legge e si scrive solo con le funzioni qui sotto.

create or replace function public.correggi_colore_pratica(la_morosita uuid, il_colore text, il_motivo text, il_colore_attuale text, l_automatico text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    if not (public.e_admin() or public.ha_funzione('istruttoria') or public.ha_funzione('gestore_pratica')) then
        raise exception 'Il colore lo corregge il gestore pratiche o il credit manager' using errcode = '42501';
    end if;
    if il_colore not in ('verde', 'giallo', 'rosso') or il_colore_attuale not in ('verde', 'giallo', 'rosso') or l_automatico not in ('verde', 'giallo', 'rosso') then
        raise exception 'Colore non valido' using errcode = '22023';
    end if;
    if il_colore = il_colore_attuale then
        raise exception 'La pratica ha già questo colore' using errcode = '22023';
    end if;
    if il_motivo is null or length(btrim(il_motivo)) < 5 then
        raise exception 'Scrivi il motivo della correzione' using errcode = '22023';
    end if;
    if not exists (select 1 from public.pratiche_morosita where id = la_morosita) then
        raise exception 'Pratica non trovata' using errcode = 'P0002';
    end if;
    insert into public.correzioni_colore_pratica (morosita_id, corretto_da, da_colore, a_colore, auto_al_momento, motivo)
    values (la_morosita, public.mia_persona(), il_colore_attuale, il_colore, l_automatico, btrim(il_motivo));
end;
$$;

-- Per tutti gli interni: l'ultima correzione di ogni pratica, senza il motivo (serve a calcolare il colore).
create or replace function public.correzioni_colore_attive()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select case when public.e_interno() then coalesce(jsonb_object_agg(x.pratica, jsonb_build_object(
               'aColore', x.a_colore, 'autoAlMomento', x.auto_al_momento, 'il', x.corretto_il, 'da', x.chi)), '{}'::jsonb)
           else '{}'::jsonb end
      from (
        select distinct on (c.morosita_id) coalesce(m.codice, m.id::text) as pratica, c.a_colore, c.auto_al_momento, c.corretto_il,
               (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = c.corretto_da) as chi
          from public.correzioni_colore_pratica c join public.pratiche_morosita m on m.id = c.morosita_id
         order by c.morosita_id, c.corretto_il desc
      ) x;
$$;

-- Il registro completo: Amministrazione e Responsabile Clienti.
create or replace function public.registro_correzioni_colore()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
    if not (public.e_admin() or public.ha_funzione('resp_amministrativo') or public.ha_funzione('amministrazione') or public.ha_funzione('responsabile_operativo')) then
        raise exception 'Il registro lo leggono Amministrazione e Responsabile Clienti' using errcode = '42501';
    end if;
    return (select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id::text, 'pratica', coalesce(m.codice, m.id::text), 'il', c.corretto_il,
        'chi', (select trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')) from public.persone p where p.id = c.corretto_da),
        'daColore', c.da_colore, 'aColore', c.a_colore, 'motivo', c.motivo) order by c.corretto_il desc), '[]'::jsonb)
      from public.correzioni_colore_pratica c join public.pratiche_morosita m on m.id = c.morosita_id);
end;
$$;

revoke all on function public.correggi_colore_pratica(uuid, text, text, text, text) from public, anon;
revoke all on function public.correzioni_colore_attive() from public, anon;
revoke all on function public.registro_correzioni_colore() from public, anon;
grant execute on function public.correggi_colore_pratica(uuid, text, text, text, text) to authenticated;
grant execute on function public.correzioni_colore_attive() to authenticated;
grant execute on function public.registro_correzioni_colore() to authenticated;
