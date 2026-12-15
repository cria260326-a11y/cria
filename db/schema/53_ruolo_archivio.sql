-- CRIA — 53: nuova funzione interna «Addetto contratti e archivio» (chiave: archivio)
-- Reparto Legale. Ritira i contratti firmati in originale e li archivia.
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
        'tesoreria', 'resp_amministrativo', 'resp_legale', 'resp_prodotto', 'direzione', 'dpo', 'marketing', 'it'));

    for nome_vincolo in
        select c.conname from pg_constraint c
         where c.conrelid = 'public.visibilita_regole'::regclass and c.contype = 'c'
           and pg_get_constraintdef(c.oid) ilike '%funzione%in%'
    loop
        execute format('alter table public.visibilita_regole drop constraint %I', nome_vincolo);
    end loop;
    alter table public.visibilita_regole add constraint visibilita_regole_funzione_check check (funzione in (
        'responsabile_operativo', 'istruttoria', 'incassi', 'assistenza', 'archivio', 'gestore_pratica', 'indennizzi',
        'tesoreria', 'resp_amministrativo', 'resp_legale', 'resp_prodotto', 'direzione', 'dpo', 'marketing', 'it'));
end $$;

-- Vede le pratiche e i documenti che gli sono assegnati, non altro.
insert into public.visibilita_regole (dato, funzione, livello) values
    ('pratiche', 'archivio', 'assegnati'), ('documenti', 'archivio', 'assegnati')
on conflict (dato, funzione) do nothing;
