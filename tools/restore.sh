#!/usr/bin/env bash
# ---------------------------------------------------------------------
# Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
# Restauração do banco plataforma_ead em um servidor PostgreSQL 16 NOVO
# (cenário de desastre: o servidor original foi perdido). Entrega 6.
#
# Uso (como usuário do sistema com acesso ao superusuário postgres):
#   tools/restore.sh /var/backups/plataforma_ead/diario/plataforma_ead_2026-12-01_0200.dump \
#                    /var/backups/plataforma_ead/diario/papeis_2026-12-01_0200.sql
#
# Passos:
#   1. confere a soma sha256 dos dois arquivos;
#   2. recria perfis e usuários (os erros "role ... already exists" são esperados);
#   3. restaura o banco com --create (recria o banco com fuso horário e permissões);
#   4. atualiza as estatísticas (ANALYZE) para o planejador escolher bons planos.
# Depois: definir de novo as senhas dos usuários de login (não vão no backup)
# e rodar os testes da pasta testes/ para confirmar que está tudo certo.
# ---------------------------------------------------------------------
set -euo pipefail

DUMP="${1:?informe o arquivo .dump}"
PAPEIS="${2:?informe o arquivo papeis_*.sql}"
HOST="${HOST:-}"   # vazio = conexão local pelo socket
CONEXAO=(); [ -n "$HOST" ] && CONEXAO=(-h "$HOST")
BANCO="plataforma_ead"

for f in "$DUMP" "$PAPEIS"; do
    if [ -f "$f.sha256" ]; then
        (cd "$(dirname "$f")" && sha256sum --check --quiet "$(basename "$f").sha256")
        echo "soma sha256 conferida: $f"
    else
        echo "AVISO: $f.sha256 não encontrado, seguindo sem conferir"
    fi
done

if psql "${CONEXAO[@]}" -U postgres -Atqc "SELECT 1 FROM pg_database WHERE datname = '$BANCO'" | grep -q 1; then
    echo "ERRO: o banco $BANCO já existe neste servidor. Restaure em um servidor novo"
    echo "      ou renomeie o atual antes (ALTER DATABASE $BANCO RENAME TO ${BANCO}_antigo)."
    exit 1
fi

echo "== perfis e usuários"
psql "${CONEXAO[@]}" -U postgres -d postgres -q -f "$PAPEIS" 2>&1 | grep -v "already exists" || true

echo "== banco (pg_restore --create)"
pg_restore "${CONEXAO[@]}" -U postgres -d postgres --create --exit-on-error "$DUMP"

echo "== estatísticas"
psql "${CONEXAO[@]}" -U postgres -d "$BANCO" -q -c "ANALYZE"

echo "Restauração concluída. Defina as senhas: ALTER ROLE app_ead PASSWORD '...'; (e os demais logins)"
