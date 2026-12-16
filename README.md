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

`~/.config/herdr-app` é um symlink para a pasta do repo, e o app grava os próprios arquivos ali.
O `.gitignore` ignora tudo nessa pasta, menos o que está liberado: ao criar um mod, layout ou tema, libere-o lá.
Não rode `git clean -x`, que apaga o estado do app.

Em uma máquina nova, com `~/.config/herdr-app` ainda inexistente:

```bash
mkdir -p ~/.config/herdr   # evita que logs e sockets do herdr caiam no repo
stow herdr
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
