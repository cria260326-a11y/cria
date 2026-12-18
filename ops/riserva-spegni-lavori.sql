-- CRIA — spegne TUTTI i lavori programmati «cria-…» del database su cui si lancia.
-- Si usa:
--   • sulla RISERVA, subito dopo averla preparata e ogni volta che si torna al principale
--     (una riserva ferma non deve fare chiusure di mese, bonifici, avvisi…);
--   • sul PRINCIPALE, prima di riversarci i dati della riserva quando si torna indietro.
-- riversa-riserva.sh si rifiuta di scrivere su un database che ha lavori accesi.
select jobname, cron.unschedule(jobname) as spento
  from cron.job where jobname like 'cria-%' order by jobname;
-- L'invio email/SMS, se era acceso, si spegne anche nella configurazione.
select public.disattiva_invio_coda();
