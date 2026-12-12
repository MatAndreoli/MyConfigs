#!/usr/bin/env bash
# Instalado como /usr/local/bin/NOME-backup.sh; lê /etc/restic-NOME.env.
set -euo pipefail

ENV_FILE=${ENV_FILE:-/etc/restic-$(basename "$0" -backup.sh).env}

set -a
source "$ENV_FILE"
set +a
: "${SOURCE:?defina SOURCE em $ENV_FILE}"

# --- passos de preparação (ex.: dump de banco, ver seção 10 da doc) ---

restic backup "$SOURCE" --exclude-caches --exclude '*.tmp'
restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune

# aviso de sucesso (opcional)
[ -z "${HC_URL:-}" ] || curl -fsS -m 10 "$HC_URL" >/dev/null
