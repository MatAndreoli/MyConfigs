#!/usr/bin/env bash
# Testes do install.sh e dos scripts de backup: cópia de backup/, raiz falsa (DESTDIR)
# e comandos externos simulados no PATH. Não usa sudo nem toca no sistema.
# Uso: bash backup/test.sh
set -euo pipefail

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
ORIG="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$TMP/backup" STUBS="$TMP/bin" LOG="$TMP/log" OUT="$TMP/out"
export LOG
mkdir -p "$STUBS"

for c in systemctl apt-get pacman restic sqlite3 rsync curl; do
  cat > "$STUBS/$c" <<'EOF'
#!/bin/sh
name=$(basename "$0")
echo "$name $*" >> "$LOG"
case "$name $*" in
  "systemctl is-enabled"*) for last; do :; done; [ -f "$LOG.enabled-$last" ]; exit ;;
esac
[ -z "${FAIL_MATCH:-}" ] || case "$name $*" in *"$FAIL_MATCH"*) exit 1 ;; esac
EOF
  chmod +x "$STUBS/$c"
done

fail() { echo "FALHOU: $*"; echo "--- saída"; cat "$OUT" 2>/dev/null; echo "--- chamadas"; cat "$LOG" 2>/dev/null; exit 1; }
has() { grep -qF -- "$2" "$1" || fail "esperava '$2' em $1"; }
hasnt() { ! grep -qF -- "$2" "$1" || fail "não esperava '$2' em $1"; }
mode() { [ "$(stat -c %a "$1")" = "$2" ] || fail "modo de $1 deveria ser $2"; }

# cenário limpo: cópia nova de backup/ e raiz falsa vazia
reset() {
  rm -rf "$SRC" "$TMP/root" "$LOG"*
  cp -r "$ORIG" "$SRC"
  R="$TMP/root"; mkdir -p "$R/root"; : > "$LOG"
}
run() { PATH="$STUBS:$PATH" DESTDIR="$R" SKIP_DEPS="${SKIP_DEPS-1}" bash "$SRC/install.sh" "$@" > "$OUT" 2>&1; }
# preenche o env de um backup com valores falsos, com as chaves do modelo
fill() {
  mkdir -p "$R/etc"
  sed -e 's/SEU_ACCOUNT_ID/conta/; s/COLE_AQUI/falso/; s#/CAMINHO/.*#/dados#; s/NOME$/x/' \
    "$SRC/$1/env.example" > "$R/etc/restic-$1.env"
}
password() { echo senha-falsa > "$R/root/.restic-pass"; }
second_job() { cp -r "$SRC/_template" "$SRC/outro"; }

echo "== lista e estados"
reset; second_job
run; has "$OUT" "vw                   não instalado"; has "$OUT" "outro"; hasnt "$OUT" "_template"
run vw; run; has "$OUT" "vw                   instalado, desligado"
: > "$LOG.enabled-vw-backup.timer"
run; has "$OUT" "vw                   ativo"

echo "== argumentos inválidos não instalam nada"
reset
for bad in nada _template ../vw "vw nada"; do
  run $bad && fail "aceitou '$bad'"
  has "$OUT" "backup desconhecido"
  [ ! -e "$R/etc" ] || fail "'$bad' criou arquivos"
done
run disable && fail "disable sem nome passou"
has "$OUT" "informe ao menos um nome"
if [ "$(id -u)" != 0 ]; then
  PATH="$STUBS:$PATH" bash "$SRC/install.sh" vw > "$OUT" 2>&1 && fail "instalou sem root"
  has "$OUT" "rode com sudo"
fi

echo "== primeira instalação deixa o timer desligado"
reset; run vw
has "$OUT" "timer ainda desligado"
hasnt "$LOG" "systemctl enable"
cmp "$SRC/vw/env.example" "$R/etc/restic-vw.env" || fail "env difere do modelo"
cmp "$SRC/vw/backup.sh" "$R/usr/local/bin/vw-backup.sh" || fail "script difere"
mode "$R/etc/restic-vw.env" 600
mode "$R/usr/local/bin/vw-backup.sh" 700
has "$R/etc/systemd/system/vw-backup.service" "ExecStart=/usr/local/bin/vw-backup.sh"
has "$R/etc/systemd/system/vw-backup.timer" "OnCalendar=*-*-* 03:00:00"
has "$R/etc/systemd/system/vw-backup.timer" "Persistent=true"

echo "== só liga com env preenchido e senha"
reset; fill vw; run vw
hasnt "$LOG" "systemctl enable"
reset; password; run vw
hasnt "$LOG" "systemctl enable"
reset; fill vw; password; run vw
has "$LOG" "systemctl enable --now vw-backup.timer"
has "$OUT" "timer ligado"

echo "== rodar de novo preserva o env e não cria cópia do script"
env_antes=$(cat "$R/etc/restic-vw.env")
run vw
[ "$(cat "$R/etc/restic-vw.env")" = "$env_antes" ] || fail "env foi alterado"
! compgen -G "$R/usr/local/bin/*.bak-*" > /dev/null || fail "criou cópia sem necessidade"

echo "== script alterado ganha cópia antes de ser trocado"
echo "# antigo" > "$R/usr/local/bin/vw-backup.sh"
run vw
has "$(compgen -G "$R/usr/local/bin/vw-backup.sh.bak-*")" "# antigo"
cmp "$SRC/vw/backup.sh" "$R/usr/local/bin/vw-backup.sh" || fail "script não foi trocado"

echo "== novo horário vai para o timer e reinicia só o que já estava ligado"
: > "$LOG"; echo '*-*-* 04:30:00' > "$SRC/vw/schedule"
run vw
has "$R/etc/systemd/system/vw-backup.timer" "OnCalendar=*-*-* 04:30:00"
has "$LOG" "systemctl daemon-reload"
has "$LOG" "systemctl try-restart vw-backup.timer"

echo "== env sem variável do modelo: mantém o script antigo e segue com os outros"
reset; second_job; fill vw; sed -i '/^VW_DATA=/d' "$R/etc/restic-vw.env"
mkdir -p "$R/usr/local/bin"; echo "# em uso" > "$R/usr/local/bin/vw-backup.sh"
run vw outro && fail "deveria sair com erro"
has "$OUT" "adicione VW_DATA"
has "$R/usr/local/bin/vw-backup.sh" "# em uso"
[ -x "$R/usr/local/bin/outro-backup.sh" ] || fail "o segundo backup não foi instalado"

echo "== disable desliga só o escolhido"
reset; second_job; run disable vw
has "$LOG" "systemctl disable --now vw-backup.timer"
hasnt "$LOG" "outro-backup.timer"

echo "== dependências"
reset; SKIP_DEPS=0 run vw
has "$LOG" "apt-get install -y restic sqlite3 rsync curl"

# ---- scripts de backup ----
# job <script> <linhas do env...>: roda o script com um env falso
job() {
  local script=$1; shift
  : > "$LOG"; printf '%s\n' "$@" > "$TMP/env"
  PATH="$STUBS:$PATH" ENV_FILE="$TMP/env" STAGE="$TMP/stage" bash "$script" > "$OUT" 2>&1
}
FORGET="restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune"

echo "== vw/backup.sh"
reset
job "$SRC/vw/backup.sh" VW_DATA=/dados HC_URL=https://exemplo.invalid/ping || fail "vw falhou"
has "$LOG" "sqlite3 /dados/db.sqlite3 .backup '$TMP/stage/db.sqlite3'"
has "$LOG" "rsync -a --delete --exclude db.sqlite3* --exclude icon_cache --exclude tmp /dados/ $TMP/stage/files/"
has "$LOG" "restic backup $TMP/stage"
has "$LOG" "$FORGET"
has "$LOG" "curl -fsS -m 10 https://exemplo.invalid/ping"
mode "$TMP/stage" 700
job "$SRC/vw/backup.sh" VW_DATA=/dados HC_URL= || fail "vw sem HC_URL falhou"
hasnt "$LOG" "curl"
FAIL_MATCH="restic backup" job "$SRC/vw/backup.sh" VW_DATA=/dados HC_URL=https://exemplo.invalid/ping \
  && fail "ignorou erro do restic"
hasnt "$LOG" "restic forget"; hasnt "$LOG" "curl"
job "$SRC/vw/backup.sh" HC_URL= && fail "rodou sem VW_DATA"
has "$OUT" "defina VW_DATA"; hasnt "$LOG" "restic"

echo "== _template/backup.sh"
job "$SRC/_template/backup.sh" SOURCE=/dados HC_URL= || fail "modelo falhou"
has "$LOG" "restic backup /dados --exclude-caches --exclude *.tmp"
has "$LOG" "$FORGET"; hasnt "$LOG" "curl"
job "$SRC/_template/backup.sh" HC_URL= && fail "rodou sem SOURCE"
has "$OUT" "defina SOURCE"
# sem ENV_FILE, o nome do env vem do nome do script instalado
cp "$SRC/_template/backup.sh" "$TMP/zz-teste-backup.sh"
PATH="$STUBS:$PATH" bash "$TMP/zz-teste-backup.sh" > "$OUT" 2>&1 && fail "rodou sem env"
has "$OUT" "/etc/restic-zz-teste.env"

echo "OK: todos os testes passaram"
