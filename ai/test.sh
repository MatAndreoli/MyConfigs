#!/usr/bin/env bash
# Testes do install.sh: cópia de ai/, HOME falso e comandos externos falsos no PATH.
set -euo pipefail
ROOT="$(mktemp -d)"; trap 'rm -rf "$ROOT"' EXIT
cp -r "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" "$ROOT/ai"
AI_DIR="$ROOT/ai"; rm -rf "$AI_DIR"/skillshare/skills/{tdd,animate}
export HOME="$ROOT/home" LOG="$ROOT/log"
# manifesto pequeno, com as duas skills que o stub "baixa"
MANIFEST='{"entries":{"tdd":{"tree_hash":"v1"},"animate":{"tree_hash":"v1"}}}'
echo "$MANIFEST" > "$AI_DIR/skillshare/skills/.metadata.json"
STUBS="$ROOT/bin"; mkdir -p "$HOME" "$STUBS"; cd "$ROOT"
for c in claude skillshare opencode; do
  cat > "$STUBS/$c" <<'EOF'
#!/bin/sh
echo "$(basename "$0") $*" >> "$LOG"
[ -z "${FAIL_MATCH:-}" ] || case "$(basename "$0") $*" in *"$FAIL_MATCH"*) exit 1;; esac
# "skillshare install" sem argumentos restaura as skills do manifesto
if [ "$(basename "$0") $*" = "skillshare install" ]; then
  for s in tdd animate; do mkdir -p "$HOME/.config/skillshare/skills/$s"; echo "name: $s" > "$HOME/.config/skillshare/skills/$s/SKILL.md"; done
fi
EOF
  chmod +x "$STUBS/$c"
done
run() { PATH="$STUBS:$PATH" SKIP_DEPS=1 bash "$AI_DIR/install.sh" "$@"; }
trap 'echo "FALHOU na linha $LINENO"' ERR
oc="$HOME/.config/opencode/opencode.json"

echo "== links, backup e segredos"
mkdir -p "$HOME/.claude" "$HOME/.config/ai" "$HOME/.config/skillshare"
echo mine > "$HOME/.claude/settings.json"; echo velho > "$HOME/.config/skillshare/config.yaml"
echo 'GITHUB_PERSONAL_ACCESS_TOKEN=x' > "$HOME/.config/ai/secrets.env"; touch "$HOME/.bashrc"
run >/dev/null; run >/dev/null
[ "$(readlink "$HOME/.claude/settings.json")" = "$AI_DIR/claude/settings.json" ]
[ "$(cat "$HOME"/.claude/settings.json.bak-*)" = mine ]
[ "$(ls "$HOME"/.claude/settings.json.bak-* | wc -l)" = 1 ]
[ "$(readlink "$HOME/.config/skillshare")" = "$AI_DIR/skillshare" ]
[ "$(cat "$HOME"/.config/skillshare.bak-*/config.yaml)" = velho ]
[ "$(grep -c myconfigs-ai "$HOME/.bashrc")" = 1 ]
grep -qx 'GITHUB_PERSONAL_ACCESS_TOKEN=x' "$HOME/.config/ai/secrets.env"
[ "$(stat -c %a "$HOME/.config/ai/secrets.env")" = 600 ]
[ "$(readlink -f "$HOME/.claude/CLAUDE.md")" = "$AI_DIR/AGENTS.md" ]
[ "$(readlink -f "$HOME/.config/opencode/AGENTS.md")" = "$AI_DIR/AGENTS.md" ]

echo "== skillshare e plugins"
: > "$LOG"; run >/dev/null
grep -qx 'skillshare install' "$LOG"
grep -qx 'skillshare sync --no-tui' "$LOG"
grep -qx 'skillshare sync agents --no-tui' "$LOG"
grep -qx 'skillshare sync mcp --no-tui --replace-entry claude:github --replace-entry opencode:github' "$LOG"
grep -q '^claude plugin install superpowers@claude-plugins-official' "$LOG"
grep -q '^claude plugin install cache-tax@cache-tax-mod' "$LOG"
: > "$LOG"; if FAIL_MATCH='skillshare install' run >out 2>&1; then echo "deveria ter falhado"; false; fi
grep -q 'FALHOU: skills' out
grep -qx 'skillshare sync --no-tui' "$LOG"

echo "== skill que não baixou é uma falha, mesmo com o skillshare saindo com 0"
meta="$HOME/.config/skillshare/skills/.metadata.json"
echo '{"entries":{"tdd":{},"sumiu":{}}}' > "$meta"
if run >out 2>&1; then echo "deveria ter falhado"; false; fi
grep -q 'FALHOU: skill sumiu' out
if grep -q 'FALHOU: skill tdd' out; then false; fi
echo "$MANIFEST" > "$meta"

echo "== o config.yaml do repo não fica com caminhos absolutos"
cfg="$AI_DIR/skillshare/config.yaml"
sed -i 's#~/#/home/outro/#g' "$cfg"
run >/dev/null
if grep -qE '(skills|agents|path): /' "$cfg"; then false; fi
grep -q 'path: ~/.claude/skills' "$cfg"
# o próprio skillshare expande o ~ ao gravar
cp "$STUBS/skillshare" "$ROOT/skillshare.stub"
cat > "$STUBS/skillshare" <<'EOF'
#!/bin/sh
echo "skillshare $*" >> "$LOG"
case "$*" in sync*) sed -i "s#~/#$HOME/#g" "$HOME/.config/skillshare/config.yaml";; esac
EOF
run >/dev/null 2>&1 || true
if grep -qE '(skills|agents|path): /' "$cfg"; then false; fi
cp "$ROOT/skillshare.stub" "$STUBS/skillshare"

echo "== o manifesto só muda quando a versão muda"
meta="$HOME/.config/skillshare/skills/.metadata.json"
echo '{"entries":{"tdd":{"source":"github.com/a/b","installed_at":"ontem","commit":"c1"}}}' > "$meta"; cp "$meta" "$ROOT/meta.orig"
cp "$STUBS/skillshare" "$ROOT/skillshare.stub"
cat > "$STUBS/skillshare" <<'EOF'
#!/bin/sh
echo "skillshare $*" >> "$LOG"
[ "$*" != install ] || printf '{"entries":{"tdd":{"source":"https://github.com/a/b.git","installed_at":"hoje","commit":"%s"}}}\n' "${NOVO_COMMIT:-c1}" > "$HOME/.config/skillshare/skills/.metadata.json"
EOF
run >/dev/null; cmp "$meta" "$ROOT/meta.orig"
NOVO_COMMIT=c2 run >/dev/null; [ "$(jq -r .entries.tdd.commit "$meta")" = c2 ]
cp "$ROOT/skillshare.stub" "$STUBS/skillshare"

echo "== migração do npx skills"
rm -rf "$HOME/.claude/skills" "$HOME/.agents/skills" "$HOME/.config/opencode/skills" "$HOME/.config/ai/backup"
mkdir -p "$HOME/.agents/skills/tdd" "$HOME/.claude/skills" "$HOME/.config/opencode/skills/revealjs" "$ROOT/sistema/omarchy"
echo antiga > "$HOME/.agents/skills/tdd/SKILL.md"
ln -s ../../.agents/skills/tdd "$HOME/.claude/skills/tdd"
ln -s "$AI_DIR/skills/revealjs" "$HOME/.claude/skills/revealjs"
ln -s "$ROOT/sistema/omarchy" "$HOME/.agents/skills/omarchy"
ln -s "$HOME/.agents/skills/omarchy" "$HOME/.claude/skills/omarchy"
run >/dev/null; run >/dev/null
[ ! -e "$HOME/.claude/skills/tdd" ] && [ ! -L "$HOME/.claude/skills/tdd" ]
[ ! -L "$HOME/.claude/skills/revealjs" ]
[ ! -e "$HOME/.config/opencode/skills/revealjs" ]
# quem lê ~/.agents/skills (Codex, Pi) continua com a skill, agora a mesma do skillshare
[ "$(readlink "$HOME/.agents/skills/tdd")" = "$HOME/.config/skillshare/skills/tdd" ]
[ "$(cat "$HOME"/.config/ai/backup/agents-skills-tdd-*/SKILL.md)" = antiga ]
# skill que não é do manifesto fica como está
[ "$(readlink "$HOME/.claude/skills/omarchy")" = "$HOME/.agents/skills/omarchy" ]
# o que não estava em ~/.agents/skills não é criado lá
[ ! -e "$HOME/.agents/skills/animate" ]

echo "== opencode.json e MCPs de navegador"
rm -f "$HOME/.config/ai/install.conf" "$oc"; : > "$LOG"; run >/dev/null
[ "$(jq -r .default_agent "$oc")" = hefesto ]
[ "$(jq -r '.mcp // {} | keys | length' "$oc")" = 0 ]
if grep -q 'add-json' "$LOG"; then false; fi
# o que o skillshare (ou você) gravou continua; as chaves do repo prevalecem
echo '{"default_agent":"outro","minha":1,"mcp":{"github":{"type":"remote"}}}' > "$oc"; run >/dev/null
[ "$(jq -r .default_agent "$oc")" = hefesto ]
[ "$(jq -r .minha "$oc")" = 1 ]
[ "$(jq -r .mcp.github.type "$oc")" = remote ]
printf '#!/bin/sh\n' > "$HOME/chrome"; chmod +x "$HOME/chrome"
: > "$LOG"; CHROME_BIN="$HOME/chrome" run --browser >/dev/null
[[ $(jq -r '.mcp.playwright.command|join(" ")' "$oc") == *"--executable-path $HOME/chrome"* ]]
[ "$(jq -r .mcp.github.type "$oc")" = remote ]
grep -q '^claude mcp add-json -s user playwright {.*'"$HOME/chrome" "$LOG"
# a escolha fica gravada; sem mudança de conteúdo não há backup novo
n=$(ls "$oc".bak-* | wc -l); sleep 1; jq -c . "$oc" > t && mv t "$oc"; CHROME_BIN="$HOME/chrome" run >/dev/null
[ "$(ls "$oc".bak-* | wc -l)" = "$n" ]
rm -f "$HOME/.config/ai/install.conf" "$oc"; CHROME_BIN=/nao/existe run --browser >out
grep -qi 'chrom' out; [ "$(jq -r '.mcp // {} | keys | length' "$oc")" = 0 ]

echo "== segredos não sobrescrevem o ambiente, rc sem quebra de linha final"
rm -f "$HOME/.config/ai/secrets.env"; printf 'export ANTES=1' > "$HOME/.bashrc"
run >/dev/null
[ "$(GITHUB_PERSONAL_ACCESS_TOKEN=ja_exportado bash -c '. "$HOME/.bashrc"; echo "$GITHUB_PERSONAL_ACCESS_TOKEN"')" = ja_exportado ]
grep -qx 'export ANTES=1' "$HOME/.bashrc"

echo "== update"
printf '#!/bin/sh\necho "git $*" >> "$LOG"\ncase "$*" in *ls-files*) printf "%%s" "${GIT_CONFLICT:-}";; esac\n' > "$STUBS/git"; chmod +x "$STUBS/git"
: > "$LOG"; if GIT_CONFLICT=ai/claude/settings.json run update >out 2>&1; then echo "update com conflito deveria falhar"; false; fi
grep -qi 'conflito' out
if grep -q '^skillshare' "$LOG"; then false; fi
: > "$LOG"; run update >/dev/null
grep -q '^git .*pull --rebase --autostash' "$LOG"
grep -qx 'skillshare update --all' "$LOG"
grep -q '^claude plugin update cache-tax@cache-tax-mod' "$LOG"
[ "$(grep -n '^skillshare update --all$' "$LOG" | cut -d: -f1)" -lt "$(grep -n '^skillshare sync --no-tui$' "$LOG" | tail -1 | cut -d: -f1)" ]
grep -q 'PATH=.*opencode/bin.*myconfigs-ai' "$HOME/.bashrc"

echo "== update rebaixa o que mudou de versão no repo"
meta="$HOME/.config/skillshare/skills/.metadata.json"
echo "$MANIFEST" > "$meta"
echo velha > "$HOME/.config/skillshare/skills/tdd/marca"; echo igual > "$HOME/.config/skillshare/skills/animate/marca"
printf '#!/bin/sh\necho "git $*" >> "$LOG"\ncase "$*" in *pull*) jq -c ".entries.tdd.tree_hash=\\"v2\\"" "%s" > "%s.n" && mv "%s.n" "%s";; esac\n' "$meta" "$meta" "$meta" "$meta" > "$STUBS/git"
rm -rf "$HOME/.config/ai/backup"; run update >/dev/null
[ ! -e "$HOME/.config/skillshare/skills/tdd/marca" ]
[ "$(cat "$HOME"/.config/ai/backup/skill-tdd-*/marca)" = velha ]
[ -e "$HOME/.config/skillshare/skills/animate/marca" ]
rm "$STUBS/git"

echo "== dependências"
for c in git node curl; do
  printf '#!/bin/sh\necho "%s $*" >> "$LOG"\n' "$c" > "$STUBS/$c"; chmod +x "$STUBS/$c"
done
oc_version() { printf '#!/bin/sh\necho "%s"\n' "$1" > "$STUBS/opencode"; }
rm "$STUBS/skillshare"
deps() { : > "$LOG"; SKIP_DEPS=0 PATH="$STUBS:/usr/bin:/bin" bash "$AI_DIR/install.sh" >/dev/null 2>&1 || true; }
oc_version 1.19.6; deps
grep -q '^curl .*opencode.ai/v2/install' "$LOG"
command -v skillshare >/dev/null || grep -q '^curl .*runkids/skillshare/main/install.sh' "$LOG"
oc_version 'opencode v2.5.1'; deps
if grep -q 'opencode.ai' "$LOG"; then false; fi

echo OK
