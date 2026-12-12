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

## Backups (restic + R2)

Não usa o stow: os arquivos vão para `/etc` e `/usr/local/bin` e precisam de sudo.
Cada diretório em `backup/` é um backup, instalado separadamente.

```bash
~/MyConfigs/backup/install.sh                     # lista e mostra o estado
sudo ~/MyConfigs/backup/install.sh vw             # instala e liga (aceita vários nomes)
sudo ~/MyConfigs/backup/install.sh disable vw     # desliga o timer
```

O instalador diz o que falta preencher; rode de novo depois para ligar o timer.

### Máquina nova (vw)

As seções citadas são de [backup/restic-backup.md](backup/restic-backup.md).

1. Uma vez por conta: crie o bucket e um token R2 por máquina (seção 1) e o check no healthchecks.io.
2. Clone o repositório em `~/MyConfigs`.
3. Crie `/root/.restic-pass`. Repositório existente: use a **mesma** senha. Novo: seção 3.
   Guarde uma cópia fora do Vaultwarden.
4. `sudo ~/MyConfigs/backup/install.sh vw`
5. Preencha `/etc/restic-vw.env` (`sudo nano`).
6. Só para repositório novo: `restic init` (seção 5).
7. Rode o instalador de novo para ligar o timer.
8. Faça o primeiro backup e confira o log:
   `sudo systemctl start vw-backup.service` e `journalctl -u vw-backup.service -e`
9. Teste uma restauração (seção 8).

O instalador não confere se o `restic init` foi feito nem se o `VW_DATA` existe: o passo 8 confirma.
Continuam manuais: `restic check` (seção 12), repetir o teste de restauração, restaurar de
verdade (seção 11) e a segunda cópia fora do R2.

### Outras operações
Para mudar o horário, edite `backup/NOME/schedule` e rode o instalador de novo (um timer
já ligado é reiniciado). Não edite em `/etc/systemd/system`: o arquivo é gerado de novo.

Backup novo (ex.: pihole): `cp -r backup/_template backup/pihole`, troque `NOME` no
`env.example` e ajuste o `backup.sh`. O horário padrão é 03:00; para mudar, crie
`backup/pihole/schedule` com o valor do `OnCalendar` (ex.: `*-*-* 03:30:00`).

Segredos ficam só em `/etc/restic-NOME.env` e `/root/.restic-pass`, nunca no repositório.
Referência completa (R2, restauração, manutenção): [backup/restic-backup.md](backup/restic-backup.md).
Testes: `bash backup/test.sh`.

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
