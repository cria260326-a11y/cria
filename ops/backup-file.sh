#!/usr/bin/env bash
# ═════════════════════════════════════════════════════════════════════════════
# CRIA — copia notturna dei FILE dei documenti (PDF, foto): il magazzino
# «documenti» di Supabase, che pg_dump non copia.
#
# Uso:  backup-file.sh cloud     (sul server del secondo provider)
#       backup-file.sh pc        (sul PC del reparto tecnico; su Windows backup-file.ps1)
#
# Cosa fa:
#   1. copia INCREMENTALE con rclone: in  <CRIA_FILE_DIR>/corrente  c'è lo
#      specchio del magazzino con la stessa struttura (una cartella per cliente);
#      si copiano solo i file nuovi o cambiati. Un file cambiato o sparito dal
#      magazzino NON si perde: la versione vecchia va in
#      <CRIA_FILE_DIR>/storico/<AAAAMMGG_HHMMSS>/ con lo stesso percorso.
#   2. documenti cancellati PER PRIVACY (conservazione scaduta, candidato
#      rifiutato, diritto all'oblio, richiesta del DPO): il loro file si toglie
#      SUBITO dalla copia e da TUTTO lo storico. L'elenco lo dà il database
#      (tabella file_cancellati, tipo «privacy»). I documenti cancellati a mano
#      da un dipendente (tipo «manuale»), le sostituzioni e le sparizioni normali
#      restano recuperabili nello storico per 30 giorni.
#      conservazione: lo storico più vecchio di 30 giorni si cancella.
#   3. verifica con le impronte: per ogni documento vivo del database
#      (percorso + impronta SHA-256) controlla che il file ci sia nella copia e
#      che l'impronta coincida.
#   4. esito in stato_backup (contenuto «file»): ok solo se non manca niente e
#      nessuna impronta è diversa.
#
# Variabili d'ambiente (nessun segreto nel file):
#   CRIA_FILE_SORGENTE   il magazzino, come remoto rclone (obbligatoria), es. cria-s3:documenti
#                        Le credenziali S3 del remoto vanno nelle variabili di rclone:
#                        RCLONE_CONFIG_CRIAS3_TYPE=s3, RCLONE_CONFIG_CRIAS3_PROVIDER=Other,
#                        RCLONE_CONFIG_CRIAS3_ENDPOINT=…, RCLONE_CONFIG_CRIAS3_ACCESS_KEY_ID=…,
#                        RCLONE_CONFIG_CRIAS3_SECRET_ACCESS_KEY=…, RCLONE_CONFIG_CRIAS3_REGION=…
#                        (e allora CRIA_FILE_SORGENTE=crias3:documenti)
#   CRIA_FILE_DIR        cartella della copia (obbligatoria)
#   CRIA_DB_URL          database da cui leggere percorsi e impronte (obbligatoria)
#   CRIA_ESITO_DB_URL    dove scrivere l'esito (facoltativa, predefinito CRIA_DB_URL)
#   CRIA_BACKUP_GIORNI   giorni di storico (facoltativa, predefinito 30)
# ═════════════════════════════════════════════════════════════════════════════
set -uo pipefail
destinazione="${1:-}"
case "$destinazione" in cloud|pc) ;; *) echo "Uso: $0 cloud|pc" >&2; exit 2;; esac
: "${CRIA_FILE_SORGENTE:?Manca CRIA_FILE_SORGENTE (il magazzino, come remoto rclone)}"
: "${CRIA_FILE_DIR:?Manca CRIA_FILE_DIR (cartella della copia)}"
: "${CRIA_DB_URL:?Manca CRIA_DB_URL (per leggere le impronte)}"
giorni="${CRIA_BACKUP_GIORNI:-30}"
case "$giorni" in ''|*[!0-9]*) echo "CRIA_BACKUP_GIORNI non è un numero" >&2; exit 2;; esac
esito_url="${CRIA_ESITO_DB_URL:-$CRIA_DB_URL}"
quando="$(date -u +%Y%m%d_%H%M%S)"
corrente="$CRIA_FILE_DIR/corrente"; storico="$CRIA_FILE_DIR/storico"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

registra() {   # $1 = ok|errore  $2 = dimensione  $3 = note
    if ! psql "$esito_url" -X -q -v ON_ERROR_STOP=1 -v dest="$destinazione" -v esito="$1" -v dim="${2:-}" \
             -v arch="file_${quando}" -v note="${3:-}" >/dev/null <<'SQL'
select public.registra_backup(:'dest', :'esito', nullif(:'dim','')::bigint, :'arch', nullif(:'note',''), 'file');
SQL
    then
        echo "ATTENZIONE: esito non registrato nel database" >&2
    fi
}

command -v rclone >/dev/null 2>&1 || { echo "rclone non installato" >&2; registra errore "" "rclone non installato"; exit 1; }
mkdir -p "$corrente" "$storico" || exit 2

# 1. copia incrementale (solo nuovi e cambiati; le versioni vecchie nello storico)
if ! rclone sync "$CRIA_FILE_SORGENTE" "$corrente" --backup-dir "$storico/$quando" --checksum --quiet 2>"$tmp/rclone.txt"; then
    note="copia non riuscita: $(tail -c 300 "$tmp/rclone.txt" | tr '\n' ' ')"
    echo "$note" >&2; registra errore "" "$note"; exit 1
fi
cambiati=0; [ -d "$storico/$quando" ] && cambiati="$(find "$storico/$quando" -type f | wc -l | tr -d ' ')"

# 2a. documenti cancellati per privacy: via dalla copia e da tutto lo storico
if ! psql "$CRIA_DB_URL" -X -At -v ON_ERROR_STOP=1 >"$tmp/cancellati.txt" 2>"$tmp/psql0.txt" <<'SQL'
select distinct percorso from public.file_cancellati where tipo = 'privacy' and il > now() - interval '40 days' order by percorso;
SQL
then
    note="elenco dei file cancellati non letto dal database: $(tail -c 200 "$tmp/psql0.txt" | tr '\n' ' ')"
    echo "$note" >&2; registra errore "" "$note"; exit 1
fi
privacy=0
while IFS= read -r percorso; do
    [ -z "$percorso" ] && continue
    case "$percorso" in /*|*..*) continue;; esac          # solo percorsi dentro la copia
    for f in "$corrente/$percorso" "$storico"/*/"$percorso"; do
        if [ -f "$f" ]; then rm -f "$f" && privacy=$((privacy + 1)); fi
    done
done <"$tmp/cancellati.txt"
find "$storico" -mindepth 1 -type d -empty -delete 2>/dev/null

# 2b. conservazione: via le cartelle di storico più vecchie di N giorni (dal nome)
limite="$(date -u -d "-$giorni days" +%Y%m%d 2>/dev/null || date -u -v-"$giorni"d +%Y%m%d)"
tolti=0
for d in "$storico"/*/; do
    [ -d "$d" ] || continue
    nome="$(basename "$d")"
    case "$nome" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]_*) ;; *) continue;; esac
    if [ "${nome:0:8}" -lt "$limite" ]; then rm -rf "$d" && tolti=$((tolti + 1)); fi
done

# 3. verifica con le impronte del database
if ! psql "$CRIA_DB_URL" -X -At -F '|' -v ON_ERROR_STOP=1 >"$tmp/documenti.txt" 2>"$tmp/psql.txt" <<'SQL'
select percorso, coalesce(impronta, '') from public.documenti where cancellato_il is null and percorso is not null order by percorso;
SQL
then
    note="impronte non lette dal database: $(tail -c 200 "$tmp/psql.txt" | tr '\n' ' ')"
    echo "$note" >&2; registra errore "" "$note"; exit 1
fi
totale=0; mancanti=0; diversi=0; verificati=0; esempi=""
while IFS='|' read -r percorso impronta; do
    [ -z "$percorso" ] && continue
    totale=$((totale + 1))
    if [ ! -f "$corrente/$percorso" ]; then
        mancanti=$((mancanti + 1)); [ ${#esempi} -lt 200 ] && esempi="$esempi mancante:$percorso"; continue
    fi
    case "$impronta" in
        sha256:*)
            calcolata="sha256:$(sha256sum "$corrente/$percorso" | cut -d' ' -f1)"
            if [ "$calcolata" = "$impronta" ]; then verificati=$((verificati + 1))
            else diversi=$((diversi + 1)); [ ${#esempi} -lt 200 ] && esempi="$esempi diverso:$percorso"; fi;;
    esac
done <"$tmp/documenti.txt"

file_copia="$(find "$corrente" -type f | wc -l | tr -d ' ')"
dimensione="$(du -sb "$corrente" 2>/dev/null | cut -f1)"
note="$file_copia file nella copia, $cambiati versioni vecchie nello storico, $privacy file di documenti cancellati per privacy tolti da copia e storico, $tolti cartelle di storico oltre $giorni giorni tolte; documenti $totale: $verificati con impronta giusta, $mancanti mancanti, $diversi con impronta diversa${esempi:+ —$esempi}"
if [ "$mancanti" -gt 0 ] || [ "$diversi" -gt 0 ]; then
    echo "Copia file $destinazione con problemi: $note" >&2; registra errore "$dimensione" "$note"; exit 1
fi
echo "Copia file $destinazione ok: $note"
registra ok "$dimensione" "$note"
exit 0
