-- CRIA — 57: il mese che il proprietario non segnala vale come pagato
-- Il 12 il mese resta «non rilevato» (in verifica) e al proprietario arriva la richiesta di conferma.
-- Se non segnala nulla il mese resta così e, nel semaforo dell'inquilino, vale come pagato (lo calcola l'app).
-- Si può rieseguire.

create or replace function public.chiudi_mesi_non_rilevati(il_mese text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    quanti integer := 0;
    k record;
    loc uuid;
begin
    for k in
        select c.id, c.codice, c.canone from public.contratti c
        where c.stato <> 'concluso'
          and not exists (select 1 from public.segnalazioni s where s.contratto_id = c.id and s.mese = il_mese)
    loop
        insert into public.segnalazioni (contratto_id, mese, tipo, fonte, il, contestabile)
        values (k.id, il_mese, 'non_rilevato', 'automatica', now(), false);
        insert into public.canoni_mese (contratto_id, mese, importo_atteso, stato, fonte)
        values (k.id, il_mese, k.canone, 'non_rilevato', 'automatica')
        on conflict (contratto_id, mese) do update set stato = 'non_rilevato', fonte = 'automatica', aggiornato_il = now();
        insert into public.coperture_mese (contratto_id, mese, stato, motivo)
        values (k.id, il_mese, 'decaduta_mancata_segnalazione', 'Nessuna segnalazione entro la chiusura del mese')
        on conflict (contratto_id, mese) do update set stato = 'decaduta_mancata_segnalazione';
        -- La richiesta di conferma al proprietario.
        select p.persona_id into loc from public.posizioni p
         where p.contratto_id = k.id and p.verso = 'locatore' and p.al is null order by p.dal desc limit 1;
        if loc is not null then
            insert into public.notifiche (destinatario_id, canale, tipo, titolo, testo, link, entita_tipo, entita_id)
            values (loc, 'in_app', 'conferma_canone',
                    'Ci confermi che il canone è arrivato?',
                    'Per il mese ' || il_mese || ' non è arrivata nessuna segnalazione. Se non risponde nulla, il mese vale come pagato e non è coperto dalla garanzia. Se il canone non è arrivato, segnalalo ora.',
                    null, 'contratto', k.id);
        end if;
        quanti := quanti + 1;
    end loop;
    return quanti;
end;
$$;
revoke all on function public.chiudi_mesi_non_rilevati(text) from public, anon, authenticated;
