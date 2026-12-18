#!/usr/bin/env bash
# ═════════════════════════════════════════════════════════════════════════════
# CRIA — ripristino di un archivio di backup in un database.
#
# Uso:
#   ripristina.sh [ARCHIVIO.dump.gpg]
#     senza archivio prende il più recente di IERI (ora locale) in CRIA_BACKUP_DIR,
#     e se ieri non c'è, il più recente in assoluto.
#
# Variabili d'ambiente (nessun segreto nel file):
#   CRIA_RESTORE_URL       database DI DESTINAZIONE (obbligatoria). Per la prova
#                          mensile: un database di prova, MAI quello in uso.
#   CRIA_BACKUP_PASSPHRASE passphrase di cifratura (obbligatoria)
#   CRIA_BACKUP_DIR        cartella degli archivi (serve se non si passa l'archivio)
#   CRIA_RESTORE_OPZIONI   opzioni in più per pg_restore (facoltativa, es. "--schema=public")
#
# Alla fine stampa quante righe hanno le tabelle principali: servono per la
# prova di ripristino mensile e per capire fin dove arriva la copia.
# ═════════════════════════════════════════════════════════════════════════════
set -uo pipefail
: "${CRIA_RESTORE_URL:?Manca CRIA_RESTORE_URL (database di destinazione)}"
: "${CRIA_BACKUP_PASSPHRASE:?Manca CRIA_BACKUP_PASSPHRASE}"

archivio="${1:-}"
if [ -z "$archivio" ]; then
    : "${CRIA_BACKUP_DIR:?Manca CRIA_BACKUP_DIR (oppure indica il file da ripristinare)}"
    ieri="$(date -d yesterday +%Y%m%d 2>/dev/null || date -v-1d +%Y%m%d)"
    archivio="$(ls -1t "$CRIA_BACKUP_DIR"/cria_*_"$ieri"_*.dump.gpg 2>/dev/null | head -1)"
    [ -z "$archivio" ] && archivio="$(ls -1t "$CRIA_BACKUP_DIR"/cria_*.dump.gpg 2>/dev/null | head -1)"
fi
[ -f "$archivio" ] || { echo "Archivio non trovato: ${archivio:-nessuno}" >&2; exit 2; }
echo "Ripristino da: $archivio"

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 --output "$tmp/copia.dump" --decrypt "$archivio" 3<<<"$CRIA_BACKUP_PASSPHRASE" \
    || { echo "Non riesco a decifrare l'archivio (passphrase sbagliata?)" >&2; exit 1; }

# shellcheck disable=SC2086
pg_restore --no-owner --clean --if-exists ${CRIA_RESTORE_OPZIONI:-} --dbname "$CRIA_RESTORE_URL" "$tmp/copia.dump" 2>"$tmp/errori.txt"
errori="$(grep -c 'ERROR' "$tmp/errori.txt" || true)"
echo "Errori durante il ripristino: $errori"
[ "$errori" != "0" ] && head -20 "$tmp/errori.txt"

echo "Righe nelle tabelle principali:"
psql "$CRIA_RESTORE_URL" -X -At -F ' ' <<'SQL' | sed 's/^/  /'
select t, (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from public.%I', t), false, true, '')))[1]::text
  from unnest(array['persone','contratti','canoni_mese','segnalazioni','pratiche','pratiche_morosita',
                    'movimenti_banca','documenti','certificati','riepilogo_giornata']) t
 where to_regclass('public.' || t) is not null;
SQL
exit 0
