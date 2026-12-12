#!/usr/bin/env bash
# Instala e ativa backups, um diretório por backup. Pode rodar várias vezes.
#   install.sh                      lista os backups e o estado de cada um
#   sudo install.sh NOME...         instala e liga o timer
#   sudo install.sh disable NOME... desliga o timer
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT=${DESTDIR:-}                          # só para testes
UNITS="$ROOT/etc/systemd/system"

die() { echo "$*" >&2; exit 1; }

list() {
  local dir name state
  for dir in "$SRC"/[!_]*/; do
    name=$(basename "$dir")
    if systemctl is-enabled --quiet "$name-backup.timer" 2>/dev/null; then
      state=ativo
    elif [ -f "$UNITS/$name-backup.timer" ]; then
      state="instalado, desligado"
    else
      state="não instalado"
    fi
    printf '%-20s %s\n' "$name" "$state"
  done
}

install_one() {
  local name=$1 dir="$SRC/$1" key missing=() pass schedule
  local env="$ROOT/etc/restic-$name.env" script="$ROOT/usr/local/bin/$name-backup.sh"

  # Um env sem as variáveis do modelo quebraria o script novo: para antes de trocar.
  if [ -f "$env" ]; then
    for key in $(sed -n 's/^\([A-Z_0-9]*\)=.*/\1/p' "$dir/env.example"); do
      grep -q "^$key=" "$env" || missing+=("$key")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
      echo "$name: adicione ${missing[*]} em $env e rode de novo (modelo: $dir/env.example)" >&2
      return 1
    fi
  else
    install -D -m 600 "$dir/env.example" "$env"
  fi

  if [ -f "$script" ] && ! cmp -s "$dir/backup.sh" "$script"; then
    cp -p "$script" "$script.bak-$(date +%Y%m%d%H%M%S)"
  fi
  install -D -m 700 "$dir/backup.sh" "$script"

  # horário: arquivo opcional NOME/schedule (formato OnCalendar)
  schedule='*-*-* 03:00:00'
  [ ! -f "$dir/schedule" ] || schedule=$(cat "$dir/schedule")
  mkdir -p "$UNITS"
  cat > "$UNITS/$name-backup.service" <<EOF
[Unit]
Description=Backup $name
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/$name-backup.sh
EOF
  cat > "$UNITS/$name-backup.timer" <<EOF
[Unit]
Description=Backup agendado $name

[Timer]
OnCalendar=$schedule
Persistent=true

[Install]
WantedBy=timers.target
EOF
  systemctl daemon-reload
  # só reinicia se já estava ligado, para aplicar um horário novo
  systemctl try-restart "$name-backup.timer"

  pass=$(sed -n 's/^RESTIC_PASSWORD_FILE=//p' "$env")
  if grep -qE '^[^#]*(COLE_AQUI|SEU_ACCOUNT_ID|/CAMINHO/|/NOME$)' "$env" || [ ! -s "$ROOT$pass" ]; then
    cat <<EOF
$name: instalado, timer ainda desligado. Falta:
  1. preencher $env
  2. criar $pass (repositório existente: use a MESMA senha; novo: seção 3 da doc)
  3. repositório novo: restic init (seção 5 da doc)
Depois rode: sudo $SRC/install.sh $name
EOF
  else
    systemctl enable --now "$name-backup.timer"
    echo "$name: timer ligado. Teste: sudo systemctl start $name-backup.service"
  fi
}

[ $# -gt 0 ] || { list; exit 0; }
action=install
[ "$1" != disable ] || { action=disable; shift; }
[ $# -gt 0 ] || die "informe ao menos um nome"
# valida todos os nomes antes de mexer em qualquer coisa
for name in "$@"; do
  [[ $name =~ ^[a-z0-9][a-z0-9-]*$ && -f "$SRC/$name/backup.sh" ]] || die "backup desconhecido: $name"
done
[ -n "$ROOT" ] || [ "$(id -u)" = 0 ] || die "rode com sudo"

if [ "$action" = disable ]; then
  for name in "$@"; do systemctl disable --now "$name-backup.timer"; done
  exit 0
fi

if [ "${SKIP_DEPS:-0}" != 1 ]; then
  if command -v apt-get >/dev/null; then
    apt-get install -y restic sqlite3 rsync curl
  else
    pacman -S --needed --noconfirm restic sqlite rsync curl
  fi
fi

status=0
for name in "$@"; do install_one "$name" || status=1; done
exit $status
