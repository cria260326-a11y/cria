#!/usr/bin/env bash
# CRIA — backup sul server del SECONDO provider cloud (diverso da Supabase).
# Si lancia su quel server due volte al giorno, per esempio con cron:
#   15 1,13 * * *  /opt/cria/ops/backup-cloud.sh >> /var/log/cria-backup.log 2>&1
# Parametri: vedi backup-comune.sh (tutti da variabili d'ambiente, nessun segreto qui).
set -uo pipefail
source "$(dirname "$0")/backup-comune.sh"
backup_cria cloud
