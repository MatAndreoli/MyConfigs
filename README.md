# MyConfigs

## Using [GNU Stow](https://www.gnu.org/software/stow/)

Install:

```bash
sudo apt install stow
```

Usage:

```bash
stow nvim
```

### herdr

Herdr writes its own files into `~/.config/herdr-app`, so stow must link files individually:

```bash
stow --no-folding herdr
```

If Herdr recreates a file while you restow (it does when one goes missing), delete that target and run stow again right away.

Herdr does not render SVG icons through symlinks, so `herdr/.stow-local-ignore` skips `*.svg`. After a fresh stow, copy them by hand:

```bash
cp herdr/.config/herdr-app/mods/tabs-anim/*.svg ~/.config/herdr-app/mods/tabs-anim/
```

## IA (Claude Code e OpenCode)

Máquina nova (Ubuntu ou Arch):

```bash
git clone https://github.com/MatAndreoli/MyConfigs.git ~/MyConfigs
~/MyConfigs/ai/install.sh
```

Depois, uma vez por máquina:

1. Descomente e preencha as linhas de `~/.config/ai/secrets.env` e abra um shell novo.
2. Faça login: `claude` e `opencode auth login`.

| Comando | O que faz |
|---|---|
| `ai/install.sh` | instala; pode rodar várias vezes |
| `ai/install.sh update` | `git pull`, reinstala, atualiza skills e plugins |
| `ai/install.sh --browser` | inclui os MCPs playwright e chrome-devtools (exige Chrome/Chromium); a escolha fica gravada |

Skills, agentes e MCPs são do [skillshare](https://github.com/runkids/skillshare); `~/.config/skillshare`
aponta para `ai/skillshare/`. Depois de mudar algo, faça commit do que aparecer lá.

- Skill de terceiros: `skillshare install <repo> -s <nome>` e `skillshare sync`.
- Skill própria: crie em `ai/skillshare/skills/<nome>/` e libere no `ai/skillshare/.gitignore`.
- MCP: `skillshare mcp add` e `skillshare sync mcp`.

Arquivos que já existiam viram `<nome>.bak-<data>`; skills antigas vão para `~/.config/ai/backup/`.
O Claude Code grava no `ai/claude/settings.json`: revise antes do commit, o repositório é público.
Testes: `bash ai/test.sh`.
