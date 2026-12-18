# ═════════════════════════════════════════════════════════════════════════════
# CRIA — copia notturna dei FILE dei documenti sul PC del reparto tecnico (Windows).
# Stessa logica di backup-file.sh: rclone sync incrementale con storico delle
# versioni vecchie, conservazione 30 giorni, verifica con le impronte SHA-256 del
# database, esito in stato_backup (contenuto «file», destinazione «pc»).
#
# Serve: rclone.exe e psql.exe nel PATH. Pianificazione: Utilità di
# pianificazione, ogni notte (es. 02:30):
#   powershell -NoProfile -ExecutionPolicy Bypass -File C:\cria\ops\backup-file.ps1
#
# Variabili d'ambiente (nessun segreto qui): CRIA_FILE_SORGENTE, CRIA_FILE_DIR,
# CRIA_DB_URL (obbligatorie); CRIA_ESITO_DB_URL, CRIA_BACKUP_GIORNI (facoltative);
# le credenziali S3 nelle variabili RCLONE_CONFIG_<REMOTO>_… (vedi backup-file.sh);
# la password del database in PGPASSWORD o in %APPDATA%\postgresql\pgpass.conf.
# ═════════════════════════════════════════════════════════════════════════════
$ErrorActionPreference = 'Stop'
$destinazione = 'pc'
function Serve($nome) {
    $v = [Environment]::GetEnvironmentVariable($nome)
    if ([string]::IsNullOrWhiteSpace($v)) { throw "Manca la variabile $nome" }
    return $v
}
$sorgente = Serve 'CRIA_FILE_SORGENTE'
$cartella = Serve 'CRIA_FILE_DIR'
$dbUrl    = Serve 'CRIA_DB_URL'
$esitoUrl = if ($env:CRIA_ESITO_DB_URL) { $env:CRIA_ESITO_DB_URL } else { $dbUrl }
$giorni   = if ($env:CRIA_BACKUP_GIORNI) { [int]$env:CRIA_BACKUP_GIORNI } else { 30 }
$quando   = (Get-Date).ToUniversalTime().ToString('yyyyMMdd_HHmmss')
$corrente = Join-Path $cartella 'corrente'
$storico  = Join-Path $cartella 'storico'
New-Item -ItemType Directory -Force -Path $corrente, $storico | Out-Null

function Registra($esito, $dimensione, $note) {
    $dim = if ($dimensione) { "$dimensione" } else { '' }
    # La query passa da standard input: con -c psql non sostituisce le variabili.
    "select public.registra_backup(:'dest', :'esito', nullif(:'dim','')::bigint, :'arch', nullif(:'note',''), 'file');" |
        & psql $esitoUrl -X -q -v ON_ERROR_STOP=1 -v "dest=$destinazione" -v "esito=$esito" -v "dim=$dim" -v "arch=file_$quando" -v "note=$note" | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Warning 'Esito non registrato nel database' }
}

# 1. copia incrementale
& rclone sync $sorgente $corrente --backup-dir (Join-Path $storico $quando) --checksum --quiet
if ($LASTEXITCODE -ne 0) { Registra 'errore' $null 'copia non riuscita (rclone)'; throw 'copia non riuscita' }
$cartellaOggi = Join-Path $storico $quando
$cambiati = if (Test-Path $cartellaOggi) { (Get-ChildItem -Recurse -File $cartellaOggi).Count } else { 0 }

# 2a. documenti cancellati per PRIVACY: via dalla copia e da TUTTO lo storico, subito (quelli cancellati a mano restano nello storico 30 giorni)
$cancellati = "select distinct percorso from public.file_cancellati where tipo = 'privacy' and il > now() - interval '40 days' order by percorso;" |
    & psql $dbUrl -X -At -v ON_ERROR_STOP=1
if ($LASTEXITCODE -ne 0) { Registra 'errore' $null 'elenco dei file cancellati non letto dal database'; throw 'elenco dei file cancellati non letto' }
$privacy = 0
foreach ($percorso in $cancellati) {
    if (-not $percorso -or $percorso.StartsWith('/') -or $percorso.Contains('..')) { continue }
    $relativo = $percorso -replace '/', '\'
    $candidati = @(Join-Path $corrente $relativo) + @(Get-ChildItem -Directory $storico | ForEach-Object { Join-Path $_.FullName $relativo })
    foreach ($f in $candidati) { if (Test-Path -LiteralPath $f -PathType Leaf) { Remove-Item -LiteralPath $f -Force; $privacy++ } }
}

# 2b. conservazione dello storico (dal nome della cartella)
$limite = (Get-Date).ToUniversalTime().AddDays(-$giorni).ToString('yyyyMMdd')
$tolti = 0
Get-ChildItem -Directory $storico | Where-Object { $_.Name -match '^\d{8}_' -and $_.Name.Substring(0, 8) -lt $limite } |
    ForEach-Object { Remove-Item -Recurse -Force $_.FullName; $tolti++ }

# 3. verifica con le impronte
$righe = "select percorso || '|' || coalesce(impronta, '') from public.documenti where cancellato_il is null and percorso is not null order by percorso;" |
    & psql $dbUrl -X -At -v ON_ERROR_STOP=1
if ($LASTEXITCODE -ne 0) { Registra 'errore' $null 'impronte non lette dal database'; throw 'impronte non lette' }
$totale = 0; $mancanti = 0; $diversi = 0; $verificati = 0; $esempi = ''
foreach ($riga in $righe) {
    if (-not $riga) { continue }
    $percorso, $impronta = $riga -split '\|', 2
    $totale++
    $file = Join-Path $corrente ($percorso -replace '/', '\')
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { $mancanti++; if ($esempi.Length -lt 200) { $esempi += " mancante:$percorso" }; continue }
    if ($impronta -like 'sha256:*') {
        $calcolata = 'sha256:' + (Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash.ToLower()
        if ($calcolata -eq $impronta) { $verificati++ } else { $diversi++; if ($esempi.Length -lt 200) { $esempi += " diverso:$percorso" } }
    }
}
$fileCopia = (Get-ChildItem -Recurse -File $corrente).Count
$dimensione = (Get-ChildItem -Recurse -File $corrente | Measure-Object -Sum Length).Sum
$note = "$fileCopia file nella copia, $cambiati versioni vecchie nello storico, $privacy file di documenti cancellati per privacy tolti da copia e storico, $tolti cartelle di storico oltre $giorni giorni tolte; documenti ${totale}: $verificati con impronta giusta, $mancanti mancanti, $diversi con impronta diversa$(if ($esempi) { ' —' + $esempi })"
if ($mancanti -gt 0 -or $diversi -gt 0) { Registra 'errore' $dimensione $note; throw "Copia file con problemi: $note" }
Write-Output "Copia file pc ok: $note"
Registra 'ok' $dimensione $note
