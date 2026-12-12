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
Para mudar o horário, edite `backup/NOME/schedule` e rode o instalador de novo (um timer
já ligado é reiniciado). Não edite em `/etc/systemd/system`: o arquivo é gerado de novo.

Backup novo (ex.: pihole): `cp -r backup/_template backup/pihole`, troque `NOME` no
`env.example` e ajuste o `backup.sh`. O horário padrão é 03:00; para mudar, crie
`backup/pihole/schedule` com o valor do `OnCalendar` (ex.: `*-*-* 03:30:00`).

Segredos ficam só em `/etc/restic-NOME.env` e `/root/.restic-pass`, nunca no repositório.
Referência completa (R2, restauração, manutenção): [backup/restic-backup.md](backup/restic-backup.md).
Testes: `bash backup/test.sh`.
