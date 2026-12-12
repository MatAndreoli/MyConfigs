#!/usr/bin/env bash
# Backup do Vaultwarden com restic. Configuração em /etc/restic-vw.env.
set -euo pipefail

ENV_FILE=${ENV_FILE:-/etc/restic-vw.env}
STAGE=${STAGE:-/var/backups/vaultwarden}

set -a
source "$ENV_FILE"                        # RESTIC_*, AWS_*, VW_DATA, HC_URL
set +a
: "${VW_DATA:?defina VW_DATA em $ENV_FILE}"

install -d -m 700 "$STAGE"
sqlite3 "$VW_DATA/db.sqlite3" ".backup '$STAGE/db.sqlite3'"
rsync -a --delete --exclude 'db.sqlite3*' --exclude icon_cache --exclude tmp \
  "$VW_DATA/" "$STAGE/files/"

restic backup "$STAGE"
restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune

# aviso de sucesso (opcional)
[ -z "${HC_URL:-}" ] || curl -fsS -m 10 "$HC_URL" >/dev/null
