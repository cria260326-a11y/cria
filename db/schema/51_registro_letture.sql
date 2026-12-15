-- CRIA — Lotto 2c: registro delle letture e "chi può vedere questo cliente"
begin;

-- Chi ha aperto un fascicolo. Una riga ogni 10 minuti per la stessa persona e lo stesso fascicolo,
-- così il registro resta leggibile. Lo legge solo chi controlla (admin, DPO): vedi accessi_controllo.
create or replace function public.registra_accesso(il_tipo text, l_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare io uuid := public.mia_persona();
begin
    if io is null or not public.e_interno() then return; end if;
    if exists (select 1 from public.accessi_log
                where attore_id = io and entita_tipo = il_tipo and entita_id = l_id
                  and il > now() - interval '10 minutes') then return; end if;
    insert into public.accessi_log (attore_id, entita_tipo, entita_id, tipo) values (io, il_tipo, l_id, 'normale');
end $$;
revoke all on function public.registra_accesso(text, uuid) from public, anon;
grant execute on function public.registra_accesso(text, uuid) to authenticated;

-- Chi può vedere questa persona, con le regole attive adesso e i nomi di chi le ha.
-- La possono chiamare solo il super admin, il DPO e il Responsabile Clienti.
create or replace function public.chi_puo_vedere(la_persona uuid)
returns table (dato text, funzione text, livello text, nomi text)
language sql stable security definer set search_path = '' as $$
    select v.dato, v.funzione, v.livello,
        (select string_agg(distinct trim(coalesce(p.nome, '') || ' ' || coalesce(p.cognome, '')), ', ')
           from public.ruoli r
           join public.persone p on p.id = r.persona_id
          where r.ruolo = 'interno' and r.funzione = v.funzione
            and (v.livello in ('tutto_lettura', 'tutto_modifica')
                 or exists (select 1 from public.assegnazioni a
                             where a.al is null and a.persona_id = r.persona_id
                               and ((a.entita_tipo = 'persona' and a.entita_id = la_persona)
                                    or (a.entita_tipo = 'pratica'
                                        and a.entita_id in (select id from public.pratiche where persona_id = la_persona)))))
        ) as nomi
      from public.visibilita_regole v
     where v.livello in ('assegnati', 'sotto_di_lui', 'tutto_lettura', 'tutto_modifica')
       and (public.e_admin() or public.ha_funzione('dpo') or public.ha_funzione('responsabile_operativo'))
     order by v.dato, v.funzione;
$$;
revoke all on function public.chi_puo_vedere(uuid) from public, anon;
grant execute on function public.chi_puo_vedere(uuid) to authenticated;

commit;
