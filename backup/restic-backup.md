# Backup com restic + Cloudflare R2 (referência de comandos)

Exemplo: Vaultwarden. Para outros backups, veja a seção 10.

> **Com este repositório, use o `install.sh`** (passo a passo no [README](../README.md)).
> As seções 6, 9 e 10 descrevem a versão manual, que o instalador substitui: não crie
> script, `.service` ou `.timer` na mão, porque o instalador os sobrescreve.

## 1. Cloudflare (painel)

- R2 Object Storage → Create bucket: `vw-backup` (classe Standard)
- R2 → Manage API Tokens → Create API token
  - Permissão: somente "Workers R2 Storage Bucket Item" (Read + Edit)
  - Escopo: somente o bucket `vw-backup`
  - Um token por máquina (ex.: `omarchy`, `oracle-vm`)
- Anote: Account ID, Access Key ID, Secret Access Key (o secret aparece uma vez)

## 2. Instalar ferramentas

```bash
# Arch / Omarchy
sudo pacman -S --needed restic sqlite rsync

# Ubuntu (VM)
sudo apt install -y restic sqlite3 rsync
```

## 3. Senha do restic (guardar FORA do Vaultwarden)

```bash
sudo install -m 600 /dev/null /root/.restic-pass
openssl rand -base64 32 | sudo tee /root/.restic-pass
```

## 4. Arquivo de ambiente: /etc/restic-vw.env

```bash
sudo install -m 600 /dev/null /etc/restic-vw.env
sudo nano /etc/restic-vw.env
```

```bash
RESTIC_REPOSITORY=s3:https://SEU_ACCOUNT_ID.r2.cloudflarestorage.com/vw-backup
RESTIC_PASSWORD_FILE=/root/.restic-pass
AWS_ACCESS_KEY_ID=COLE_AQUI
AWS_SECRET_ACCESS_KEY=COLE_AQUI
AWS_DEFAULT_REGION=auto
```

## 5. Inicializar o repositório (uma vez)

```bash
sudo bash -c 'set -a; source /etc/restic-vw.env; set +a; restic init'
```

## 6. Script: /usr/local/bin/vw-backup.sh

```bash
sudo nano /usr/local/bin/vw-backup.sh
sudo chmod 700 /usr/local/bin/vw-backup.sh
```

```bash
#!/usr/bin/env bash
set -euo pipefail

DATA=/CAMINHO/ABSOLUTO/vaultwarden/vw-data
STAGE=/var/backups/vaultwarden

set -a
source /etc/restic-vw.env
set +a

install -d -m 700 "$STAGE"
sqlite3 "$DATA/db.sqlite3" ".backup '$STAGE/db.sqlite3'"
rsync -a --delete --exclude 'db.sqlite3*' --exclude icon_cache --exclude tmp \
  "$DATA/" "$STAGE/files/"

restic backup "$STAGE"
restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune

# descomente depois de criar o check no healthchecks.io
# curl -fsS -m 10 https://hc-ping.com/SEU-UUID >/dev/null
```

## 7. Rodar e conferir

```bash
sudo /usr/local/bin/vw-backup.sh
sudo bash -c 'set -a; source /etc/restic-vw.env; set +a; restic snapshots'
```

## 8. Testar a restauração

```bash
sudo bash -c 'set -a; source /etc/restic-vw.env; set +a; restic restore latest --target /tmp/teste'
sudo find /tmp/teste -name db.sqlite3
sudo sqlite3 "$(sudo find /tmp/teste -name db.sqlite3)" "PRAGMA integrity_check;"
sudo rm -rf /tmp/teste
```

Resultado esperado: `ok`.

## 9. Agendar

### Opção A: systemd timer (recomendado; roda atrasado se a máquina estava desligada)

`/etc/systemd/system/vw-backup.service`
```ini
[Unit]
Description=Backup Vaultwarden

[Service]
Type=oneshot
ExecStart=/usr/local/bin/vw-backup.sh
```

`/etc/systemd/system/vw-backup.timer`
```ini
[Unit]
Description=Backup diario Vaultwarden

[Timer]
OnCalendar=*-*-* 03:00:00
Persistent=true

[Install]
WantedBy=timers.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now vw-backup.timer
systemctl list-timers vw-backup.timer
sudo systemctl start vw-backup.service      # rodar agora
journalctl -u vw-backup.service -e          # logs
```

### Opção B: cron

```bash
echo '0 3 * * * root /usr/local/bin/vw-backup.sh' | sudo tee /etc/cron.d/vw-backup
```

## 10. Reaproveitar para outros backups

Para cada backup novo, crie um repositório separado (outro caminho no bucket) e um env próprio.

```bash
sudo install -m 600 /dev/null /etc/restic-NOME.env
sudo nano /etc/restic-NOME.env
```

```bash
RESTIC_REPOSITORY=s3:https://SEU_ACCOUNT_ID.r2.cloudflarestorage.com/vw-backup/NOME
RESTIC_PASSWORD_FILE=/root/.restic-pass
AWS_ACCESS_KEY_ID=COLE_AQUI
AWS_SECRET_ACCESS_KEY=COLE_AQUI
AWS_DEFAULT_REGION=auto
```

(Para isolar mais, crie outro bucket e outro token.)

```bash
sudo bash -c 'set -a; source /etc/restic-NOME.env; set +a; restic init'
```

Template de script: `/usr/local/bin/NOME-backup.sh`

```bash
#!/usr/bin/env bash
set -euo pipefail

SOURCE=/CAMINHO/A/PROTEGER

set -a
source /etc/restic-NOME.env
set +a

# --- passos de preparação (ex.: dump de banco) ---
# Postgres:  docker exec CONTAINER pg_dump -U USER DB > /var/backups/NOME/dump.sql
# MySQL:     docker exec CONTAINER mysqldump -u USER -pSENHA DB > /var/backups/NOME/dump.sql
# SQLite:    sqlite3 /caminho/db.sqlite3 ".backup '/var/backups/NOME/db.sqlite3'"

restic backup "$SOURCE" --exclude-caches --exclude '*.tmp'
restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune
# curl -fsS -m 10 https://hc-ping.com/UUID-DO-NOME >/dev/null
```

Depois: `chmod 700`, teste manual, um par `.service`/`.timer` com o nome novo e um check separado no healthchecks.io.

## 11. Restaurar de verdade (Vaultwarden)

```bash
cd /CAMINHO/vaultwarden
docker compose down
sudo bash -c 'set -a; source /etc/restic-vw.env; set +a; restic restore latest --target /tmp/restore'
sudo rm -f vw-data/db.sqlite3 vw-data/db.sqlite3-wal vw-data/db.sqlite3-shm
sudo cp /tmp/restore/var/backups/vaultwarden/db.sqlite3 vw-data/
sudo rsync -a /tmp/restore/var/backups/vaultwarden/files/ vw-data/
sudo rm -rf /tmp/restore
docker compose up -d
```

Ajuste o dono dos arquivos, se necessário: `sudo chown -R USUARIO:USUARIO vw-data`.

## 12. Manutenção

```bash
# atalho: carregar o ambiente na sessão atual
sudo -i
set -a; source /etc/restic-vw.env; set +a

restic snapshots                  # listar
restic ls latest | head -30       # arquivos do último snapshot
restic stats                      # tamanho do repositório
restic check                      # integridade da estrutura
restic check --read-data-subset=10%   # verifica também parte dos dados
restic unlock                     # remove lock travado após falha
restic restore SNAPSHOT_ID --target /tmp/x    # restaurar versão específica
restic forget SNAPSHOT_ID --prune             # apagar um snapshot
```

## 13. Checklist

- Senha do restic guardada fora do Vaultwarden
- Check no healthchecks.io criado e URL colocada no script
- Restauração testada (seção 8)
- Um token R2 por máquina; revogar no painel se vazar
- Segunda cópia fora do R2 (ex.: `rsync` para outra máquina via Tailscale)