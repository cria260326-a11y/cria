#!/usr/bin/env bash
# CRIA — copia FISICA sul PC del reparto tecnico (Linux o Mac).
# Due volte al giorno, sfalsata rispetto al cloud, per esempio:
#   45 1,13 * * *  $HOME/cria/ops/backup-pc.sh >> $HOME/cria/backup.log 2>&1
# Su Windows usare backup-pc.ps1.
# Parametri: vedi backup-comune.sh (tutti da variabili d'ambiente, nessun segreto qui).
set -uo pipefail
source "$(dirname "$0")/backup-comune.sh"
backup_cria pc
