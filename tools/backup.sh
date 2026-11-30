#!/usr/bin/env bash
# ---------------------------------------------------------------------
# Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
# Backup diário do banco plataforma_ead (Entrega 6).
#
# Roda NO SERVIDOR do banco, agendado pelo cron (todo dia às 02:00):
#   0 2 * * *  /opt/plataforma-ead/tools/backup.sh >> /var/log/backup-ead.log 2>&1
#
# Gera, a cada execução:
#   plataforma_ead_AAAA-MM-DD_HHMM.dump   banco inteiro (formato custom, comprimido)
#   papeis_AAAA-MM-DD_HHMM.sql            perfis e usuários (sem senhas)
#   *.sha256                              soma de verificação de cada arquivo
#
# Retenção (esquema avô-pai-filho):
#   diario/   últimos 7 dias
#   semanal/  cópia de domingo, últimas 4 semanas
#   mensal/   cópia do dia 1, últimos 12 meses
#
# Usa o usuário backup_ead (perfil ead_backup: lê tudo, não grava nada).
# A senha fica em ~/.pgpass do usuário do sistema que roda o cron, nunca aqui.
# ---------------------------------------------------------------------
set -euo pipefail

BANCO="${BANCO:-plataforma_ead}"
USUARIO="${USUARIO:-backup_ead}"
HOST="${HOST:-}"   # vazio = conexão local pelo socket
CONEXAO=(); [ -n "$HOST" ] && CONEXAO=(-h "$HOST")
DESTINO="${DESTINO:-/var/backups/plataforma_ead}"
# Cópia fora do servidor (ex.: "rclone copy" ou "aws s3 cp"). Vazio = não copia.
COPIA_EXTERNA="${COPIA_EXTERNA:-}"

DATA="$(date +%Y-%m-%d_%H%M)"
mkdir -p "$DESTINO/diario" "$DESTINO/semanal" "$DESTINO/mensal"
cd "$DESTINO/diario"

DUMP="${BANCO}_${DATA}.dump"
PAPEIS="papeis_${DATA}.sql"

echo "[$(date '+%F %T')] início do backup de $BANCO"

# 1) banco inteiro: estrutura, dados, functions, triggers, views e permissões
pg_dump "${CONEXAO[@]}" -U "$USUARIO" -d "$BANCO" --format=custom --compress=6 --file="$DUMP"

# 2) papéis do servidor (o pg_dump não leva os CREATE ROLE)
pg_dumpall "${CONEXAO[@]}" -U "$USUARIO" --roles-only --no-role-passwords --file="$PAPEIS"

# 3) confere se o arquivo abre (um dump corrompido falha aqui, e não no dia do desastre)
pg_restore --list "$DUMP" > /dev/null

# 4) soma de verificação para detectar arquivo alterado ou corrompido depois
sha256sum "$DUMP"   > "$DUMP.sha256"
sha256sum "$PAPEIS" > "$PAPEIS.sha256"

# 5) cópias semanal (domingo) e mensal (dia 1)
[ "$(date +%u)" = "7" ]  && cp "$DUMP" "$DUMP.sha256" "$PAPEIS" "$PAPEIS.sha256" "$DESTINO/semanal/"
[ "$(date +%d)" = "01" ] && cp "$DUMP" "$DUMP.sha256" "$PAPEIS" "$PAPEIS.sha256" "$DESTINO/mensal/"

# 6) retenção
find "$DESTINO/diario"  -type f -mtime +7   -delete
find "$DESTINO/semanal" -type f -mtime +28  -delete
find "$DESTINO/mensal"  -type f -mtime +365 -delete

# 7) cópia fora do servidor (regra 3-2-1: um backup não pode morrer junto com o servidor)
if [ -n "$COPIA_EXTERNA" ]; then
    $COPIA_EXTERNA "$DESTINO"
fi

echo "[$(date '+%F %T')] fim: $DUMP ($(du -h "$DUMP" | cut -f1))"
