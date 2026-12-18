#!/usr/bin/env bash
# ═════════════════════════════════════════════════════════════════════════════
# CRIA — il backup, parte comune. Non si lancia da solo: lo usano
# backup-cloud.sh (server su un altro provider) e backup-pc.sh (PC del
# reparto tecnico).
#
# Cosa fa, in ordine:
#   1. copia del database (pg_dump --no-owner --format=custom)
#   2. la cifra (gpg, cifratura simmetrica AES256, passphrase da variabile)
#   3. controlla che l'archivio si possa decifrare e leggere
#   4. tiene gli ultimi 30 giorni, cancella i più vecchi
#   5. scrive l'esito nel database (tabella stato_backup): ok o errore
#
# TUTTI i parametri arrivano da variabili d'ambiente. Nessun segreto qui.
#   CRIA_DB_URL            connessione al database da copiare (obbligatoria)
#                          es. postgresql://postgres@host:5432/postgres?sslmode=require
#                          la password va in PGPASSWORD o in ~/.pgpass, non nell'URL
#   CRIA_BACKUP_PASSPHRASE passphrase di cifratura (obbligatoria, la stessa per i due posti)
#   CRIA_BACKUP_DIR        cartella dove salvare gli archivi (obbligatoria)
#   CRIA_ESITO_DB_URL      dove scrivere l'esito (facoltativa: se manca, CRIA_DB_URL)
#   CRIA_BACKUP_GIORNI     giorni di conservazione (facoltativa, predefinito 30)
#   CRIA_DUMP_OPZIONI      opzioni in più per pg_dump (facoltativa, es. "--schema=public --schema=auth")
#   CRIA_FILE_SORGENTE     facoltativa: remoto rclone dei FILE dei documenti
#                          (es. "cria-s3:documenti"); se c'è, i file si copiano in
#                          CRIA_BACKUP_DIR/file con rclone sync
# ═════════════════════════════════════════════════════════════════════════════
set -uo pipefail

backup_cria() {
    local destinazione="$1"            # cloud | pc
    local giorni="${CRIA_BACKUP_GIORNI:-30}"
    local esito_url="${CRIA_ESITO_DB_URL:-${CRIA_DB_URL:-}}"
    local quando nome tmp archivio dimensione note=""

    : "${CRIA_DB_URL:?Manca CRIA_DB_URL (connessione al database)}"
    : "${CRIA_BACKUP_PASSPHRASE:?Manca CRIA_BACKUP_PASSPHRASE (passphrase di cifratura)}"
    : "${CRIA_BACKUP_DIR:?Manca CRIA_BACKUP_DIR (cartella degli archivi)}"
    case "$giorni" in ''|*[!0-9]*) echo "CRIA_BACKUP_GIORNI non è un numero" >&2; return 2;; esac

    mkdir -p "$CRIA_BACKUP_DIR" || return 2
    chmod 700 "$CRIA_BACKUP_DIR" 2>/dev/null || true
    quando="$(date -u +%Y%m%d_%H%M%S)"
    nome="cria_${destinazione}_${quando}.dump"
    tmp="$(mktemp -d)"
    archivio="$CRIA_BACKUP_DIR/$nome.gpg"
    trap 'rm -rf "$tmp"' RETURN

    registra() {   # $1 = ok|errore  $2 = dimensione  $3 = note
        [ -z "$esito_url" ] && return 0
        # La query passa da standard input: con -c psql non sostituisce le variabili.
        if ! psql "$esito_url" -X -q -v ON_ERROR_STOP=1 \
                 -v dest="$destinazione" -v esito="$1" -v dim="${2:-}" -v arch="$(basename "$archivio")" -v note="${3:-}" \
                 >/dev/null <<'SQL'
select public.registra_backup(:'dest', :'esito', nullif(:'dim','')::bigint, :'arch', nullif(:'note',''));
SQL
        then
            echo "ATTENZIONE: esito non registrato nel database" >&2
        fi
    }

    # 1. la copia
    # shellcheck disable=SC2086
    if ! pg_dump --no-owner --format=custom ${CRIA_DUMP_OPZIONI:-} --file "$tmp/$nome" "$CRIA_DB_URL" 2>"$tmp/errori.txt"; then
        note="pg_dump fallito: $(tail -c 400 "$tmp/errori.txt" | tr '\n' ' ')"
        echo "$note" >&2; registra errore "" "$note"; return 1
    fi

    # 2. la cifratura (la passphrase passa da un descrittore, non dalla riga di comando)
    if ! gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-fd 3 \
             --symmetric --cipher-algo AES256 --output "$archivio" "$tmp/$nome" 3<<<"$CRIA_BACKUP_PASSPHRASE"; then
        note="cifratura fallita"; echo "$note" >&2; rm -f "$archivio"; registra errore "" "$note"; return 1
    fi

    # 3. prova di lettura: l'archivio si decifra e pg_restore ne legge l'indice
    if ! gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 --decrypt "$archivio" 3<<<"$CRIA_BACKUP_PASSPHRASE" \
           | pg_restore --list >/dev/null 2>&1; then
        note="archivio illeggibile dopo la cifratura"; echo "$note" >&2; registra errore "" "$note"; return 1
    fi
    dimensione="$(wc -c < "$archivio" | tr -d ' ')"

    # File dei documenti (facoltativo): specchio del magazzino.
    if [ -n "${CRIA_FILE_SORGENTE:-}" ]; then
        if command -v rclone >/dev/null 2>&1; then
            rclone sync "$CRIA_FILE_SORGENTE" "$CRIA_BACKUP_DIR/file" --quiet || note="copia dei file non riuscita"
        else
            note="rclone mancante: file dei documenti non copiati"
        fi
    fi

    # 4. conservazione: via gli archivi più vecchi di N giorni (solo i nostri)
    local cancellati
    cancellati="$(find "$CRIA_BACKUP_DIR" -maxdepth 1 -type f -name "cria_${destinazione}_*.dump.gpg" -mtime +"$giorni" -print -delete | wc -l | tr -d ' ')"
    [ "$cancellati" != "0" ] && note="${note:+$note; }tolti $cancellati archivi oltre $giorni giorni"

    # 5. esito
    echo "Backup $destinazione ok: $archivio ($dimensione byte)${note:+ — $note}"
    registra ok "$dimensione" "$note"
    return 0
}
