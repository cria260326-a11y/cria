# ═════════════════════════════════════════════════════════════════════════════
# CRIA — copia FISICA sul PC del reparto tecnico (Windows, PowerShell 5+ o 7).
# Stessa logica di backup-pc.sh: pg_dump, cifratura gpg, prova di lettura,
# conservazione 30 giorni, esito nel database (stato_backup).
#
# Serve: PostgreSQL client (pg_dump, pg_restore, psql) e Gpg4win nel PATH.
# Pianificazione: Utilità di pianificazione di Windows, due volte al giorno
#   (es. 01:45 e 13:45): powershell -NoProfile -ExecutionPolicy Bypass -File C:\cria\ops\backup-pc.ps1
#
# TUTTI i parametri da variabili d'ambiente, nessun segreto qui:
#   CRIA_DB_URL, CRIA_BACKUP_PASSPHRASE, CRIA_BACKUP_DIR (obbligatorie)
#   CRIA_ESITO_DB_URL, CRIA_BACKUP_GIORNI (30), CRIA_DUMP_OPZIONI (facoltative)
#   La password del database in PGPASSWORD o in %APPDATA%\postgresql\pgpass.conf.
# ═════════════════════════════════════════════════════════════════════════════
$ErrorActionPreference = 'Stop'
$destinazione = 'pc'

function Serve($nome) {
    $v = [Environment]::GetEnvironmentVariable($nome)
    if ([string]::IsNullOrWhiteSpace($v)) { throw "Manca la variabile $nome" }
    return $v
}
$dbUrl      = Serve 'CRIA_DB_URL'
$passphrase = Serve 'CRIA_BACKUP_PASSPHRASE'
$cartella   = Serve 'CRIA_BACKUP_DIR'
$esitoUrl   = if ($env:CRIA_ESITO_DB_URL) { $env:CRIA_ESITO_DB_URL } else { $dbUrl }
$giorni     = if ($env:CRIA_BACKUP_GIORNI) { [int]$env:CRIA_BACKUP_GIORNI } else { 30 }
$opzioni    = if ($env:CRIA_DUMP_OPZIONI) { $env:CRIA_DUMP_OPZIONI -split '\s+' } else { @() }

New-Item -ItemType Directory -Force -Path $cartella | Out-Null
$quando   = (Get-Date).ToUniversalTime().ToString('yyyyMMdd_HHmmss')
$nome     = "cria_${destinazione}_${quando}.dump"
$tmp      = Join-Path ([IO.Path]::GetTempPath()) ("cria_" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
$dump     = Join-Path $tmp $nome
$archivio = Join-Path $cartella "$nome.gpg"

function Registra($esito, $dimensione, $note) {
    $dim = if ($dimensione) { "$dimensione" } else { '' }
    # La query passa da standard input: con -c psql non sostituisce le variabili.
    "select public.registra_backup(:'dest', :'esito', nullif(:'dim','')::bigint, :'arch', nullif(:'note',''));" |
        & psql $esitoUrl -X -q -v ON_ERROR_STOP=1 -v "dest=$destinazione" -v "esito=$esito" -v "dim=$dim" `
            -v ("arch=" + (Split-Path $archivio -Leaf)) -v "note=$note" | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Warning 'Esito non registrato nel database' }
}

# La passphrase passa da un file temporaneo leggibile solo da questo utente, non dalla riga di comando.
$fileChiave = Join-Path $tmp 'p.txt'
try {
    Set-Content -Path $fileChiave -Value $passphrase -NoNewline -Encoding ascii

    # 1. copia
    & pg_dump --no-owner --format=custom @opzioni --file $dump $dbUrl
    if ($LASTEXITCODE -ne 0) { Registra 'errore' $null 'pg_dump fallito'; throw 'pg_dump fallito' }

    # 2. cifratura
    & gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-file $fileChiave --symmetric --cipher-algo AES256 --output $archivio $dump
    if ($LASTEXITCODE -ne 0) { Registra 'errore' $null 'cifratura fallita'; throw 'cifratura fallita' }

    # 3. prova di lettura
    $prova = Join-Path $tmp 'prova.dump'
    & gpg --batch --quiet --pinentry-mode loopback --passphrase-file $fileChiave --output $prova --decrypt $archivio
    & pg_restore --list $prova | Out-Null
    if ($LASTEXITCODE -ne 0) { Registra 'errore' $null 'archivio illeggibile dopo la cifratura'; throw 'archivio illeggibile' }
    $dimensione = (Get-Item $archivio).Length

    # 4. conservazione
    $limite = (Get-Date).AddDays(-$giorni)
    $vecchi = Get-ChildItem -Path $cartella -Filter "cria_${destinazione}_*.dump.gpg" -File | Where-Object { $_.LastWriteTime -lt $limite }
    $note = ''
    if ($vecchi) { $vecchi | Remove-Item -Force; $note = "tolti $($vecchi.Count) archivi oltre $giorni giorni" }

    # 5. esito
    Write-Output "Backup pc ok: $archivio ($dimensione byte) $note"
    Registra 'ok' $dimensione $note
}
finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
