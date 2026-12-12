#!/usr/bin/env bash
# Instala e atualiza a configuração do Claude Code e do OpenCode.
# Uso: install.sh [install|update] [--browser]
set -euo pipefail

AI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="$(date +%Y%m%d%H%M%S)"
CONF_DIR="$HOME/.config/ai"
FAILED=()
BROWSER=0

backup() {
  local dest="$1.bak-$STAMP"
  mv "$1" "$dest"
  echo "backup: $dest"
}

# link <origem> <destino>: o que já existir no destino vira backup.
link() {
  local src="$1" dest="$2"
  [ "$(readlink "$dest" 2>/dev/null || true)" != "$src" ] || return 0
  mkdir -p "$(dirname "$dest")"
  [ ! -e "$dest" ] && [ ! -L "$dest" ] || backup "$dest"
  ln -s "$src" "$dest"
}

install_deps() {
  [ "${SKIP_DEPS:-0}" != 1 ] || return 0
  local sudo="" cmd missing=()
  [ "$(id -u)" = 0 ] || sudo=sudo
  for cmd in git curl jq; do
    command -v "$cmd" >/dev/null || missing+=("$cmd")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    if command -v apt-get >/dev/null; then
      $sudo apt-get update
      $sudo apt-get install -y ca-certificates "${missing[@]}"
    else
      $sudo pacman -S --needed --noconfirm "${missing[@]}"
    fi
  fi
  if ! node -e 'process.exit(+process.versions.node.split(".")[0] >= 22 ? 0 : 1)' 2>/dev/null; then
    if command -v apt-get >/dev/null; then
      curl -fsSL https://deb.nodesource.com/setup_22.x | $sudo bash -
      $sudo apt-get install -y nodejs
    else
      $sudo pacman -S --needed --noconfirm nodejs npm
    fi
  fi
  command -v claude >/dev/null || curl -fsSL https://claude.ai/install.sh | bash
  # A config deste repo é do OpenCode 2; o instalador antigo entrega a versão 1.
  opencode --version 2>/dev/null | grep -qE '^(opencode )?v?([2-9]|[1-9][0-9])\.' ||
    curl -fsSL https://opencode.ai/v2/install | bash
  command -v skillshare >/dev/null ||
    curl -fsSL https://raw.githubusercontent.com/runkids/skillshare/main/install.sh | sh
}

install_links() {
  link "$AI_DIR/AGENTS.md" "$HOME/.agents/AGENTS.md"
  link "$HOME/.agents/AGENTS.md" "$HOME/.claude/CLAUDE.md"
  link "$HOME/.agents/AGENTS.md" "$HOME/.config/opencode/AGENTS.md"
  link "$AI_DIR/claude/settings.json" "$HOME/.claude/settings.json"
  link "$AI_DIR/claude/statusline.sh" "$HOME/.claude/statusline.sh"
  # Skills, agentes e MCPs são do skillshare; a fonte dele é a pasta do repo.
  link "$AI_DIR/skillshare" "$HOME/.config/skillshare"
}

install_secrets() {
  local rc secrets="$CONF_DIR/secrets.env"
  mkdir -p "$CONF_DIR"
  [ -e "$secrets" ] || cp "$AI_DIR/secrets.env.example" "$secrets"
  chmod 600 "$secrets"
  for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
    [ -f "$rc" ] || continue
    grep -q myconfigs-ai "$rc" && continue
    [ -z "$(tail -c1 "$rc")" ] || echo >> "$rc"
    echo 'export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$PATH"; if [ -f ~/.config/ai/secrets.env ]; then set -a; . ~/.config/ai/secrets.env; set +a; fi # myconfigs-ai' >> "$rc"
  done
}

# move_away <caminho> <rótulo>: tira do lugar sem apagar, fora das pastas de skills.
move_away() {
  mkdir -p "$CONF_DIR/backup"
  mv "$1" "$CONF_DIR/backup/$2-$STAMP"
  echo "backup: $CONF_DIR/backup/$2-$STAMP"
}

# Instalações antigas (npx skills, versão anterior deste script) ganhariam do skillshare.
migrate_skills() {
  local skill name claude shared own
  for skill in "$HOME/.config/skillshare/skills"/*/; do
    [ -d "$skill" ] || continue
    skill="${skill%/}"; name="${skill##*/}"
    claude="$HOME/.claude/skills/$name"
    shared="$HOME/.agents/skills/$name"
    own="$HOME/.config/opencode/skills/$name"
    if [ -L "$claude" ]; then
      if [ "$(readlink "$claude")" = "$AI_DIR/skills/$name" ] ||
        [[ "$(readlink "$claude")" == *.agents/skills/"$name" ]]; then
        rm "$claude"
      fi
    elif [ -d "$claude" ]; then
      move_away "$claude" "claude-skills-$name"
    fi
    # Codex e Pi leem ~/.agents/skills: o lugar passa a apontar para a mesma skill.
    if [ -d "$shared" ] && [ ! -L "$shared" ]; then
      move_away "$shared" "agents-skills-$name"
      ln -s "$skill" "$shared"
    fi
    if [ -d "$own" ] && [ ! -L "$own" ]; then
      move_away "$own" "opencode-skills-$name"
    fi
  done
}

sync_skillshare() {
  local server replace=()
  skillshare sync --no-tui </dev/null || FAILED+=("sync das skills")
  skillshare sync agents --no-tui </dev/null || FAILED+=("sync dos agentes")
  # Um MCP já existente e diferente trava o sync; --replace-entry faz backup e substitui.
  for server in $(awk '/^[^ ]/ {mcp = /^mcp:/} mcp && /^    [^ ]+:$/ {sub(/:$/, "", $1); print $1}' \
    "$AI_DIR/skillshare/config.yaml"); do
    replace+=(--replace-entry "claude:$server" --replace-entry "opencode:$server")
  done
  skillshare sync mcp --no-tui "${replace[@]}" </dev/null || FAILED+=("sync dos MCPs")
}

# Restaurar skills regrava data e forma da URL no manifesto. Se as versões são as
# mesmas, devolve o arquivo original para o repo não ficar sujo em cada máquina.
restore_skills() {
  local meta="$HOME/.config/skillshare/skills/.metadata.json" before
  local versions='del(.entries[].installed_at, .entries[].source)'
  before="$(mktemp)"
  [ ! -f "$meta" ] || cp "$meta" "$before"
  skillshare install </dev/null || FAILED+=("skills (skillshare install)")
  if [ -s "$before" ] && [ "$(jq -S "$versions" "$before")" = "$(jq -S "$versions" "$meta")" ]; then
    cat "$before" > "$meta"
  fi
  rm -f "$before"
  check_skills
}

# O "skillshare install" sai com 0 mesmo quando um download falha.
check_skills() {
  local name dir="$HOME/.config/skillshare/skills"
  [ -f "$dir/.metadata.json" ] || return 0
  while read -r name; do
    [ -f "$dir/$name/SKILL.md" ] || FAILED+=("skill $name (não baixada)")
  done < <(jq -r '.entries | keys[]' "$dir/.metadata.json")
}

# O skillshare expande o ~ ao gravar o config.yaml; o arquivo vale para qualquer máquina.
portable_config() {
  sed -i -E "s#^([[:space:]]*(skills|agents|path): )($HOME|/home/[^/]+|/root)/#\\1~/#" \
    "$AI_DIR/skillshare/config.yaml"
}

install_skills() {
  portable_config
  restore_skills
  migrate_skills
  sync_skillshare
  portable_config
}

install_plugins() {
  local repo plugin
  for repo in anthropics/claude-plugins-official MatAndreoli/cache-tax; do
    # Falha aqui também significa "já existe"; o install abaixo acusa o erro real.
    claude plugin marketplace add "$repo" </dev/null >/dev/null 2>&1 || true
  done
  for plugin in superpowers@claude-plugins-official cache-tax@cache-tax-mod; do
    claude plugin install "$plugin" -y </dev/null || FAILED+=("plugin $plugin")
  done
}

find_chrome() {
  local c
  if [ -n "${CHROME_BIN:-}" ]; then
    [ -x "$CHROME_BIN" ] && echo "$CHROME_BIN"
    return
  fi
  for c in chromium google-chrome chromium-browser; do
    command -v "$c" && return
  done
  return 1
}

# opencode.json: o que já existe (inclusive o que o skillshare gravou) mais as
# chaves do repo, que prevalecem; e, com --browser, os MCPs de navegador.
install_opencode() {
  local servers='{}' chrome="" name json out tmp current
  local conf="$CONF_DIR/install.conf"
  mkdir -p "$CONF_DIR"
  [ "$BROWSER" = 0 ] || echo BROWSER=1 > "$conf"
  ! grep -qx BROWSER=1 "$conf" 2>/dev/null || BROWSER=1
  if [ "$BROWSER" = 1 ]; then
    if chrome="$(find_chrome)"; then
      servers="$(jq -c --arg chrome "$chrome" \
        'map_values(.args |= map(if . == "__CHROME__" then $chrome else . end))' "$AI_DIR/mcp-browser.json")"
    else
      echo "aviso: Chrome/Chromium não encontrado; MCPs de navegador ignorados."
    fi
  fi

  while read -r name json; do
    claude mcp remove -s user "$name" </dev/null >/dev/null 2>&1 || true
    claude mcp add-json -s user "$name" "$json" </dev/null >/dev/null || FAILED+=("MCP $name")
  done < <(jq -r 'to_entries[] | "\(.key) \(.value | tojson)"' <<<"$servers")

  out="$HOME/.config/opencode/opencode.json"
  mkdir -p "${out%/*}"
  current="$(jq -c . "$out" 2>/dev/null)" || current=""
  tmp="$(mktemp)"
  jq --argjson current "${current:-{\}}" --argjson servers "$servers" '
    . as $repo | $current * $repo
    | if ($servers | length) == 0 then . else
        .mcp += ($servers | map_values({type: "local", command: ([.command] + .args), enabled: true}))
      end' "$AI_DIR/opencode/opencode.json" > "$tmp"
  if [ -f "$out" ] && [ "$(jq -S . "$tmp")" = "$(jq -S . "$out" 2>/dev/null)" ]; then
    rm "$tmp"
  else
    [ ! -e "$out" ] && [ ! -L "$out" ] || backup "$out"
    mv "$tmp" "$out"
  fi
}

cmd_install() {
  install_deps
  install_links
  install_secrets
  install_skills
  install_plugins
  install_opencode
}

# O "skillshare install" não toca no que já existe: a skill cuja versão mudou no
# repo sai do lugar para ser baixada de novo.
drop_outdated_skills() {
  local before="$1" name dir="$AI_DIR/skillshare/skills"
  while read -r name; do
    [ ! -d "$dir/$name" ] || move_away "$dir/$name" "skill-$name"
  done < <(jq -r --slurpfile old "$before" '.entries | to_entries[]
    | select($old[0].entries[.key] != null and $old[0].entries[.key].tree_hash != .value.tree_hash)
    | .key' "$dir/.metadata.json")
}

cmd_update() {
  local before meta="$AI_DIR/skillshare/skills/.metadata.json"
  before="$(mktemp)"
  cp "$meta" "$before"
  git -C "$AI_DIR" pull --rebase --autostash
  # O autostash que não reaplica deixa marcadores de conflito e ainda sai com 0.
  if [ -n "$(git -C "$AI_DIR" ls-files -u)" ]; then
    echo "conflito no repositório: resolva (git status) e rode de novo." >&2
    exit 1
  fi
  drop_outdated_skills "$before"
  rm -f "$before"
  # Reexecuta para usar a versão do script que acabou de chegar.
  exec bash "$AI_DIR/install.sh" after-pull
}

cmd_after_pull() {
  cmd_install
  local plugin
  skillshare update --all </dev/null || FAILED+=("atualização das skills")
  sync_skillshare
  portable_config
  for plugin in superpowers@claude-plugins-official cache-tax@cache-tax-mod; do
    claude plugin update "$plugin" -y </dev/null || FAILED+=("atualização do plugin $plugin")
  done
}

main() {
  export PATH="$PATH:$HOME/.local/bin:$HOME/.opencode/bin"
  # Dentro de ai/, o skillshare tomaria a pasta skillshare/ como um projeto.
  cd "$HOME"
  local cmd=install arg
  for arg in "$@"; do
    case "$arg" in
      install | update) cmd="$arg" ;;
      after-pull) cmd=after_pull ;;
      --browser) BROWSER=1 ;;
      *) echo "uso: install.sh [install|update] [--browser]" >&2; exit 2 ;;
    esac
  done
  "cmd_$cmd"
  if [ "${#FAILED[@]}" -gt 0 ]; then
    printf 'FALHOU: %s\n' "${FAILED[@]}" >&2
    exit 1
  fi
}

main "$@"
