-- CRIA — accende i lavori programmati sul database su cui si lancia: si usa
-- quando si PASSA A LAVORARE su quel database (la riserva durante un guasto, o
-- il principale quando si torna indietro). Gli orari sono quelli dello schema
-- (UTC). L'invio email/SMS si riaccende a parte con attiva_invio_coda(url, segreto).
select cron.schedule('cria-apertura-pratiche', '40 0 12 * *', $job$select public.chiudi_mese_morosita(to_char(now(), 'YYYY-MM'))$job$);
select cron.schedule('cria-chiusura-mese', '30 0 12 * *', $job$select public.chiudi_mesi_non_rilevati(to_char(now(), 'YYYY-MM'))$job$);
select cron.schedule('cria-bonifici-canoni', '10 6 * * *', $job$select public.prepara_bonifici_canoni()$job$);
select cron.schedule('cria-pratiche-ritardo', '15 6 * * *', $job$select public.apri_pratiche_ritardo()$job$);
select cron.schedule('cria-cancella-documenti', '0 3 * * *', $job$select public.cancella_documenti_scaduti()$job$);
select cron.schedule('cria-sentinella', '*/15 * * * *', $job$select public.sentinella_reparti()$job$);
select cron.schedule('cria-verifica-documenti', '20 2 * * *', $job$select public.verifica_documenti()$job$);
select cron.schedule('cria-riepilogo-giornata', '5 23 * * *', $job$select public.riepiloga_giornata()$job$);
select jobname, schedule from cron.job where jobname like 'cria-%' order by jobname;
