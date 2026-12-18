#!/usr/bin/env bash
# ═════════════════════════════════════════════════════════════════════════════
# CRIA — riversamento notturno della copia nel progetto Supabase di RISERVA.
# Così la versione di ieri è già pronta: per lavorarci basta ripuntare pannello
# e app (RIPRISTINO.md, punto 2).
#
# Si accende SOLO mettendo le variabili: senza CRIA_RISERVA_DB_URL esce senza
# fare niente. Va lanciato ogni notte DOPO il backup cloud delle 01:15, es.:
#   45 2 * * *  /opt/cria/ops/riversa-riserva.sh >> /var/log/cria-riserva.log 2>&1
#
# Cosa fa:
#   0. SICUREZZA: se nella destinazione ci sono lavori programmati «cria-…»,
#      la destinazione è IN USO (si sta lavorando lì): si ferma e non tocca niente.
#   1. prende la copia: l'archivio cifrato più recente in CRIA_BACKUP_DIR
#      (oppure, se c'è CRIA_RISERVA_SORGENTE_URL, una copia fresca di quel database:
#      serve per TORNARE INDIETRO dalla riserva al principale)
#   2. utenti di accesso (auth.users, auth.identities): svuota e ricopia, così le
#      persone entrano nella riserva con la loro password (CRIA_RISERVA_UTENTI=0 per non farlo)
#   3. tutto lo schema public (tabelle, dati, funzioni, regole) com'era nella copia
#   4. controlla che tabelle e collegamenti siano quelli della copia
#   5. esito in stato_backup del database principale (destinazione «riserva»)
#   6. facoltativo: specchio dei file del magazzino nel magazzino della riserva
#
# La riserva va preparata UNA volta: progetto Supabase nuovo, poi tutti i file
# db/schema/*.sql in ordine, poi ops/riserva-spegni-lavori.sql (vedi RIPRISTINO.md).
#
# Variabili (nessun segreto nel file; le password in PGPASSWORD o ~/.pgpass):
#   CRIA_RISERVA_DB_URL        database di destinazione (senza: non fa niente)
#   CRIA_BACKUP_DIR            cartella degli archivi di backup-cloud.sh
#   CRIA_BACKUP_PASSPHRASE     passphrase degli archivi
#   CRIA_RISERVA_SORGENTE_URL  facoltativa: copia fresca da questo database invece dell'archivio
#   CRIA_ESITO_DB_URL          dove scrivere l'esito (di solito il principale; facoltativa)
#   CRIA_RISERVA_UTENTI        1 (predefinito) copia anche gli utenti di accesso; 0 no
#   CRIA_FILE_SORGENTE, CRIA_RISERVA_FILE  facoltative: remoti rclone dei due magazzini
# ═════════════════════════════════════════════════════════════════════════════
set -uo pipefail
if [ -z "${CRIA_RISERVA_DB_URL:-}" ]; then
    echo "Riserva non configurata (CRIA_RISERVA_DB_URL vuota): niente da fare."
    exit 0
fi
dest="$CRIA_RISERVA_DB_URL"
esito_url="${CRIA_ESITO_DB_URL:-}"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
archivio_nome=""

registra() {   # $1 = ok|errore  $2 = dimensione  $3 = note
    [ -z "$esito_url" ] && return 0
    if ! psql "$esito_url" -X -q -v ON_ERROR_STOP=1 -v esito="$1" -v dim="${2:-}" -v arch="$archivio_nome" -v note="${3:-}" >/dev/null <<'SQL'
select public.registra_backup('riserva', :'esito', nullif(:'dim','')::bigint, nullif(:'arch',''), nullif(:'note',''), 'database');
SQL
    then
        echo "ATTENZIONE: esito non registrato nel database" >&2
    fi
}
fallisci() { echo "$1" >&2; registra errore "" "$1"; exit 1; }

# 0. la destinazione è in uso?
in_uso="$(psql "$dest" -X -At -c "select count(*) from cron.job where jobname like 'cria-%'" 2>"$tmp/e0.txt")" \
    || fallisci "destinazione non raggiungibile: $(tail -c 200 "$tmp/e0.txt" | tr '\n' ' ')"
[ "$in_uso" != "0" ] && fallisci "la destinazione ha $in_uso lavori programmati: è IN USO, riversamento fermato (spegnere prima i lavori con riserva-spegni-lavori.sql)"

# 1. la copia
if [ -n "${CRIA_RISERVA_SORGENTE_URL:-}" ]; then
    archivio_nome="copia fresca"
    pg_dump --no-owner --format=custom --file "$tmp/copia.dump" "$CRIA_RISERVA_SORGENTE_URL" 2>"$tmp/e1.txt" \
        || fallisci "copia della sorgente non riuscita: $(tail -c 200 "$tmp/e1.txt" | tr '\n' ' ')"
else
    : "${CRIA_BACKUP_DIR:?Manca CRIA_BACKUP_DIR}"; : "${CRIA_BACKUP_PASSPHRASE:?Manca CRIA_BACKUP_PASSPHRASE}"
    archivio="$(ls -1t "$CRIA_BACKUP_DIR"/cria_*.dump.gpg 2>/dev/null | head -1)"
    [ -f "$archivio" ] || fallisci "nessun archivio in $CRIA_BACKUP_DIR"
    archivio_nome="$(basename "$archivio")"
    gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 --output "$tmp/copia.dump" --decrypt "$archivio" 3<<<"$CRIA_BACKUP_PASSPHRASE" \
        || fallisci "archivio non decifrabile: $archivio_nome"
fi

# 2. utenti di accesso
if [ "${CRIA_RISERVA_UTENTI:-1}" = "1" ]; then
    psql "$dest" -X -q -v ON_ERROR_STOP=1 -c "truncate auth.identities, auth.users cascade" 2>"$tmp/e2.txt" \
        || fallisci "utenti della riserva non svuotati: $(tail -c 200 "$tmp/e2.txt" | tr '\n' ' ')"
    pg_restore --no-owner --data-only --schema=auth --table=users --table=identities --dbname "$dest" "$tmp/copia.dump" 2>"$tmp/e2b.txt" \
        || fallisci "utenti non copiati: $(grep ERROR "$tmp/e2b.txt" | head -2 | tr '\n' ' ')"
fi

# 3. schema public
pg_restore --no-owner --clean --if-exists --schema=public --dbname "$dest" "$tmp/copia.dump" 2>"$tmp/e3.txt"
# Errori attesi e innocui: funzioni usate da oggetti fuori da public (regole del
# magazzino, trigger sugli utenti) non si possono togliere e quindi restano.
gravi="$(grep 'ERROR' "$tmp/e3.txt" | grep -v -e 'already exists with same argument types' -e 'because other objects depend on it' || true)"
[ -n "$gravi" ] && fallisci "errori nel riversamento: $(echo "$gravi" | head -3 | cut -c1-200 | tr '\n' ' ')"

# 4. controllo: tabelle e collegamenti come nella copia
pg_restore --list "$tmp/copia.dump" >"$tmp/indice.txt"
attese_tab="$(grep -cE ' TABLE public ' "$tmp/indice.txt" || true)"
attese_fk="$(grep -cE ' FK CONSTRAINT public ' "$tmp/indice.txt" || true)"
read -r trovate_tab trovate_fk righe_persone < <(psql "$dest" -X -At -F ' ' -c "
  select (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind in ('r', 'p')),
         (select count(*) from pg_constraint where connamespace = 'public'::regnamespace and contype = 'f'),
         (select count(*) from public.persone)")
[ "$trovate_tab" != "$attese_tab" ] && fallisci "tabelle nella riserva: $trovate_tab, nella copia: $attese_tab"
[ "$trovate_fk" != "$attese_fk" ] && fallisci "collegamenti (chiavi esterne) nella riserva: $trovate_fk, nella copia: $attese_fk"

# 6. file (facoltativo)
nota_file=""
if [ -n "${CRIA_FILE_SORGENTE:-}" ] && [ -n "${CRIA_RISERVA_FILE:-}" ]; then
    if rclone sync "$CRIA_FILE_SORGENTE" "$CRIA_RISERVA_FILE" --checksum --quiet 2>"$tmp/e6.txt"; then nota_file="; file del magazzino copiati"
    else fallisci "file del magazzino non copiati: $(tail -c 200 "$tmp/e6.txt" | tr '\n' ' ')"; fi
fi

# 5. esito
dimensione="$(wc -c <"$tmp/copia.dump" | tr -d ' ')"
note="riversamento riuscito: $trovate_tab tabelle, $trovate_fk collegamenti, $righe_persone persone (copia: $archivio_nome)$nota_file"
echo "$note"
registra ok "$dimensione" "$note"
exit 0
