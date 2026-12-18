# CRIA — Backup e ripristino (procedura del reparto informatico)

Questa è la procedura per il tecnico. Gli script stanno in questa cartella `ops/`.
Nessun segreto è scritto nei file: tutto arriva da variabili d'ambiente. **Ogni pezzo si accende solo mettendo le sue variabili**: finché mancano, lo script esce senza fare niente (riserva) oppure si ferma con un messaggio chiaro.

## 1. Cosa si copia, dove e quando

| Cosa | Script | Dove | Quando (consigliato, UTC) |
|---|---|---|---|
| Database (copia cifrata) | `backup-cloud.sh` | server del secondo provider | 01:15 e 13:15 |
| Database (copia cifrata) | `backup-pc.sh` / `backup-pc.ps1` | PC del reparto tecnico | 01:45 e 13:45 |
| File dei documenti (PDF, foto) | `backup-file.sh cloud` | server del secondo provider | 02:00 |
| File dei documenti | `backup-file.sh pc` / `backup-file.ps1` | PC del reparto tecnico | 02:30 |
| Riversamento nella riserva | `riversa-riserva.sh` | progetto Supabase di riserva | 02:45 (dopo la copia delle 01:15) |

- **Database**: `pg_dump --no-owner --format=custom`, cifrato con gpg (AES256), riletto per controllare che si apra. Nome: `cria_<cloud|pc>_<AAAAMMGG>_<HHMMSS>.dump.gpg`.
- **File**: copia incrementale con rclone. In `<cartella>/corrente` c'è lo specchio del magazzino con **una cartella per cliente**; si copiano solo i file nuovi o cambiati. Un file cambiato o sparito dal magazzino non si perde: la versione vecchia va in `<cartella>/storico/<AAAAMMGG_HHMMSS>/`, con lo stesso percorso. Lo stesso vale per un documento **cancellato a mano da un dipendente**: resta recuperabile nello storico per 30 giorni. Un documento **cancellato per privacy** (conservazione scaduta, candidato rifiutato a +30 giorni, diritto all'oblio, richiesta del DPO con `cancella_documento_privacy`) sparisce invece **subito**, la notte stessa, dalla copia e da tutto lo storico, cloud e PC. Il tipo di cancellazione lo scrive il database (tabella `file_cancellati`, «privacy» o «manuale»). Poi **verifica con le impronte**: per ogni documento del database controlla che il file ci sia e che l'impronta SHA-256 coincida. Se manca un file o un'impronta è diversa, l'esito è «errore».
- **Conservazione 30 giorni** per gli archivi del database e per lo storico dei file.
- L'esito di ogni copia (ok o errore, peso, note) finisce nella tabella `stato_backup` e si vede nel pannello: **Reparto informatico → Backup**.
- La sentinella (ogni 15 minuti) mette **rosso** il riquadro Backup se l'ultima copia del database, quella dei file o il riversamento nella riserva sono in errore, o hanno più di 26 ore. File e riserva si controllano da quando hanno registrato la prima volta. Quando il riquadro va rosso, partono gli avvisi al tecnico.

### Variabili

| Variabile | Usata da | Cosa contiene |
|---|---|---|
| `CRIA_DB_URL` | tutti | indirizzo del database principale, **senza password** (es. `postgresql://postgres@db.xxxx.supabase.co:5432/postgres?sslmode=require`) |
| `PGPASSWORD` o file `~/.pgpass` | tutti | le password dei database |
| `CRIA_BACKUP_PASSPHRASE` | database, riserva | la frase che cifra gli archivi, **uguale nei due posti**. Va in cassaforte: senza, gli archivi non si aprono |
| `CRIA_BACKUP_DIR` | database, riserva | cartella degli archivi |
| `CRIA_FILE_SORGENTE` | file, riserva | il magazzino come remoto rclone, es. `crias3:documenti` |
| `RCLONE_CONFIG_CRIAS3_TYPE=s3`, `…_PROVIDER=Other`, `…_ENDPOINT`, `…_REGION`, `…_ACCESS_KEY_ID`, `…_SECRET_ACCESS_KEY` | file, riserva | le credenziali S3 del magazzino Supabase (Impostazioni → Storage → S3) |
| `CRIA_FILE_DIR` | file | cartella della copia dei file |
| `CRIA_RISERVA_DB_URL` | riserva | database del progetto di riserva. **Finché è vuota, il riversamento non fa niente** |
| `CRIA_RISERVA_FILE` | riserva | facoltativa: il magazzino della riserva come remoto rclone |
| `CRIA_ESITO_DB_URL` | tutti | facoltativa: dove scrivere l'esito (predefinito: `CRIA_DB_URL`; per la riserva: il principale) |
| `CRIA_BACKUP_GIORNI` | tutti | facoltativa, predefinito 30 |

## 2. La riserva sempre pronta (versione di ieri subito operativa)

### Preparazione (una volta, quando si crea il progetto)
1. Nuovo progetto Supabase **di riserva** (stessa regione del principale).
2. Applicare tutti i file `db/schema/*.sql` in ordine di nome (come per il principale).
3. Spegnere i lavori programmati della riserva: una riserva ferma non deve fare chiusure di mese, bonifici o avvisi.
   ```bash
   psql "$CRIA_RISERVA_DB_URL" -f ops/riserva-spegni-lavori.sql
   ```
4. Pubblicare una seconda copia del pannello (stesso codice) con le variabili del progetto di riserva (`VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`), su un indirizzo di riserva (es. `riserva.<dominio>`). Resta pubblicata e ferma.
5. Mettere `CRIA_RISERVA_DB_URL` (e, per i file, `CRIA_RISERVA_FILE`) sul server cloud e attivare il riversamento notturno (`riversa-riserva.sh`, 02:45).

### Ogni notte (da solo)
`riversa-riserva.sh` prende l'archivio più recente e lo riversa nella riserva:
- **sicurezza**: se la riserva ha lavori programmati accesi vuol dire che ci si sta lavorando, e il riversamento si ferma senza toccare niente (esito «errore» e riquadro rosso);
- utenti di accesso (`auth.users`, `auth.identities`): ricopiati, così le persone entrano nella riserva con la loro password;
- tutto lo schema `public` (tabelle, dati, funzioni, regole);
- controllo: tabelle e collegamenti uguali a quelli della copia;
- facoltativo: i file del magazzino nel magazzino della riserva;
- esito nel principale (`stato_backup`, destinazione «riserva»).

### Passare alla riserva (guasto del principale)
1. Pannello del principale, se si apre: Registro interventi → nuovo, tipo **«Blocco generale»**, con ora e motivo. Avvisare i colleghi di non inserire dati.
2. Spegnere i lavori del principale, se il database risponde: `psql "$CRIA_DB_URL" -f ops/riserva-spegni-lavori.sql`.
3. **Accendere i lavori della riserva**: `psql "$CRIA_RISERVA_DB_URL" -f ops/riserva-accendi-lavori.sql`. Da questo momento il riversamento notturno sulla riserva si rifiuta da solo.
4. **Pannello**: il dominio principale si sposta sulla copia di riserva del pannello. Su Vercel: Domini → assegnare il dominio al progetto di riserva; oppure cambiare le due variabili `VITE_SUPABASE_URL` e `VITE_SUPABASE_PUBLISHABLE_KEY` del progetto principale e ripubblicare.
5. **App**: l'app legge indirizzo e chiave del progetto Supabase dalla sua configurazione. Va pubblicata (o attivata da remoto, se l'app lo prevede) la configurazione della riserva. Vedi F.md, contratto per l'app.
6. Se l'invio email/SMS era acceso: accenderlo sulla riserva (punto 7) con l'indirizzo della funzione della riserva.
7. Controllare il cruscotto della riserva: tutti i riquadri verdi.
8. Registrare l'intervento, tipo **«Ripristino»**: quale copia (data e ora), a che ora si è tornati operativi.
9. Ricostruire le ore mancanti tra la copia e il guasto (punto 4).

### Tornare al principale
1. Blocco generale (come sopra), breve.
2. Principale riparato e raggiungibile: **lavori del principale spenti** (`riserva-spegni-lavori.sql` sul principale).
3. Riversare **dalla riserva al principale** con una copia fresca (stesso script, direzione opposta):
   ```bash
   CRIA_RISERVA_SORGENTE_URL="$CRIA_RISERVA_DB_URL" \
   CRIA_RISERVA_DB_URL="$CRIA_DB_URL" \
   CRIA_ESITO_DB_URL="$CRIA_DB_URL" \
   CRIA_FILE_SORGENTE=<magazzino della riserva> CRIA_RISERVA_FILE=<magazzino del principale> \
     ./riversa-riserva.sh
   ```
   Il principale riceve i dati, gli utenti e (se indicati) i file della riserva, compreso quello che si è fatto durante il guasto.
4. Accendere i lavori del principale (`riserva-accendi-lavori.sql` sul principale) e **spegnere quelli della riserva** (`riserva-spegni-lavori.sql` sulla riserva).
5. Riportare il dominio (o le variabili) del pannello e la configurazione dell'app sul principale.
6. Riaccendere l'invio email/SMS sul principale, se serve.
7. Registrare l'intervento, tipo «Ripristino». La notte dopo il riversamento notturno riprende da solo.

### Senza riserva (o se anche la riserva non va)
```bash
export CRIA_RESTORE_URL='postgresql://postgres@<database-di-destinazione>:5432/postgres?sslmode=require'
./ripristina.sh                          # senza nome: la copia più recente di IERI
./ripristina.sh /percorso/cria_cloud_20261217_131500.dump.gpg   # oppure una precisa
```
Lo script decifra, ripristina e stampa i conteggi delle tabelle principali. I file si ricopiano nel magazzino da `<CRIA_FILE_DIR>/corrente` con `rclone sync <cartella>/corrente <magazzino>`.

## 3. Prova di ripristino mensile

Una volta al mese, sempre su un **database di prova**, mai su quello in uso:
1. `CRIA_RESTORE_URL=<database di prova> ./ripristina.sh` (prende la copia di ieri).
2. Controllare «Errori durante il ripristino: 0» e i conteggi delle tabelle.
3. A mesi alterni usare un archivio del **PC tecnico**.
4. Aprire 3 file a caso da `<CRIA_FILE_DIR>/corrente` e controllare che siano leggibili.
5. Registrarla nel pannello (Registro interventi, tipo **«Prova di ripristino»**) oppure in SQL, entrando come tecnico:
   ```sql
   select public.registra_intervento('backup', 'prova_ripristino',
     'Prova mensile: archivio cria_cloud_20261217_131500, 0 errori, persone 1.234, contratti 567, 3 file aperti');
   ```

## 4. Ricostruire a mano un giorno perso

Tra l'ultima copia e il guasto possono mancare al massimo circa 12 ore di lavoro.
1. **Cosa c'era a fine giornata**: la tabella `riepilogo_giornata` ha, per ogni giorno, nuove persone, contratti, segnalazioni, pratiche aperte e chiuse, morosità aperte e chiuse, movimenti di banca, documenti caricati, certificati emessi. Il riepilogo di un giorno esiste dopo la mezzanotte; se il guasto è nel giorno stesso si confronta con i registri sotto.
2. **I documenti**: ogni file nuovo ha un nome parlante nella cartella del cliente, `cognome_nome_tipodocumento_mese_ggmmaa.estensione` (es. `rossi_mario_ricevuta_dicembre_051226.pdf`; se due si scontrano, `…_051226_1432.pdf`). Il 5 dicembre 2026 è `051226`. Elenco dei file di quel giorno dal magazzino (restano anche se il database torna indietro):
   ```bash
   rclone lsf -R crias3:documenti | grep '_051226'
   ```
   Per ognuno che non ha una riga in `documenti` lo si registra di nuovo dalla scheda del cliente, senza ricaricarlo. I file salvati prima di questa regola hanno il vecchio nome (`<id>-<nome originale>`): non sono stati rinominati.
3. **I pagamenti**: i movimenti di banca del giorno si ricaricano dall'estratto conto.
4. **Il resto** (anagrafiche, contratti, segnalazioni): dalle email e dagli SMS partiti quel giorno e chiedendo ai colleghi. Il registro degli accessi dice chi ha lavorato.
5. Alla fine si confrontano i conteggi: `select public.riepiloga_giornata('2026-12-05');` ricalcola i numeri sul database ricostruito.
6. Registrare l'intervento, tipo **«Ripristino»**, con cosa è stato ricostruito e cosa no.

## 5. Accendere l'invio di email e SMS (quando ci sarà il fornitore)

1. Pubblicare la funzione `supabase/functions/invia-coda` (`supabase functions deploy invia-coda --no-verify-jwt`: la funzione controlla da sola il suo segreto).
2. Segreti della funzione (Supabase → Edge Functions → Secrets):
   - `CRIA_CODA_SEGRETO`: una frase casuale di almeno 24 caratteri;
   - `CRIA_EMAIL_ADATTATORE=http` con `CRIA_EMAIL_HTTP_URL`, `CRIA_EMAIL_HTTP_TOKEN`, `CRIA_EMAIL_MITTENTE`;
   - `CRIA_SMS_ADATTATORE=http` con `CRIA_SMS_HTTP_URL`, `CRIA_SMS_HTTP_TOKEN`, `CRIA_SMS_MITTENTE`.

   L'adattatore `http` manda `{a, da, oggetto, testo, riferimento}` all'indirizzo indicato. Se il fornitore scelto vuole un formato diverso, si aggiunge un adattatore dedicato nel file della funzione (poche righe).
3. Accendere il lavoro che la chiama ogni minuto, dal SQL editor:
   ```sql
   select public.attiva_invio_coda('https://<progetto>.supabase.co/functions/v1/invia-coda', '<stesso segreto>');
   ```
4. Spegnere: `select public.disattiva_invio_coda();`
5. Ogni messaggio: inviato → «inviato»; fallito → si riprova (fino a 5 volte), poi «errore». Il testo dei codici OTP si cancella appena il messaggio è chiuso.

## 6. Da preparare quando ci saranno gli account

- [ ] Server sul secondo provider: client PostgreSQL 16+, gpg, rclone; variabili; cron dei backup, dei file e della riserva.
- [ ] PC del reparto tecnico: client PostgreSQL, Gpg4win e rclone (Windows) oppure `postgresql-client`, `gpg` e `rclone` (Linux/Mac); variabili; attività pianificate; disco cifrato.
- [ ] Credenziali S3 del magazzino (sola lettura basta per i backup).
- [ ] Progetto Supabase di riserva e seconda copia del pannello (punto 2, preparazione).
- [ ] Passphrase in cassaforte (due persone sanno dov'è).
- [ ] Prima prova di ripristino completa, registrata come «Prova di ripristino».
- [ ] Fornitore email/SMS e accensione dell'invio (punto 5).
