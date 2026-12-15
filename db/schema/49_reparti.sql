-- Reparti: due funzioni interne nuove, Marketing e IT (Flussi della pratica v3, §1).
-- Le altre funzioni cambiano solo il nome che si legge, non la chiave nel database:
--   responsabile_operativo = Responsabile Clienti
--   istruttoria            = Gestore pratiche
--   gestore_pratica        = Credit manager
-- Si può eseguire più volte.

do $$
declare nome_vincolo text;
begin
    for nome_vincolo in
        select c.conname
          from pg_constraint c
         where c.conrelid = 'public.ruoli'::regclass
           and c.contype = 'c'
           and pg_get_constraintdef(c.oid) ilike '%funzione%in%'
    loop
        execute format('alter table public.ruoli drop constraint %I', nome_vincolo);
    end loop;

    alter table public.ruoli add constraint ruoli_funzione_check check (funzione is null or funzione in (
        'responsabile_operativo', 'istruttoria', 'incassi', 'assistenza', 'gestore_pratica', 'indennizzi',
        'tesoreria', 'resp_amministrativo', 'resp_legale', 'resp_prodotto', 'direzione', 'dpo', 'marketing', 'it'));
end $$;
