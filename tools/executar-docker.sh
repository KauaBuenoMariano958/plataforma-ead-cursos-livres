#!/usr/bin/env bash
# ---------------------------------------------------------------------
# Cria um PostgreSQL 16 descartável no Docker, executa todos os scripts
# na ordem e roda os testes. Uso (Git Bash, Linux ou macOS):
#   bash tools/executar-docker.sh
# Para remover o container depois:  docker rm -f pg-ead
# ---------------------------------------------------------------------
set -euo pipefail
export MSYS_NO_PATHCONV=1   # evita que o Git Bash (Windows) altere caminhos

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
# caminho no formato do Windows quando estiver no Git Bash (docker.exe precisa dele)
RAIZ_HOST="$(cd "$RAIZ" && (pwd -W 2>/dev/null || pwd))"
CONTAINER=pg-ead

docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
docker run -d --name "$CONTAINER" -e POSTGRES_PASSWORD=postgres -p 5432:5432 postgres:16 >/dev/null

echo "Aguardando o PostgreSQL iniciar..."
until docker exec "$CONTAINER" pg_isready -U postgres >/dev/null 2>&1; do sleep 1; done
sleep 2

docker exec "$CONTAINER" mkdir -p /projeto
docker cp "$RAIZ_HOST/sql"    "$CONTAINER:/projeto/"
docker cp "$RAIZ_HOST/testes" "$CONTAINER:/projeto/"

PSQL="docker exec $CONTAINER psql -U postgres -v ON_ERROR_STOP=1 -q -P pager=off"

echo "== 01_create_database.sql"
$PSQL -f /projeto/sql/01_create_database.sql

for arquivo in $(ls "$RAIZ/sql" | grep -E '^(0[2-9]|1[01])_.*\.sql$' | sort); do
  echo "== $arquivo"
  $PSQL -d plataforma_ead -f "/projeto/sql/$arquivo" > /dev/null
done

for teste in $(ls "$RAIZ/testes" | grep -E '\.sql$' | sort); do
  echo "== testes/$teste"
  $PSQL -d plataforma_ead -f "/projeto/testes/$teste"
done

echo
echo "Banco pronto. Conecte em localhost:5432, banco plataforma_ead, usuário postgres, senha postgres."
