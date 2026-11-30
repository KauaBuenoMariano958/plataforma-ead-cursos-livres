#!/usr/bin/env bash
# ---------------------------------------------------------------------
# Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
# Ensaio de recuperação de desastre (Entrega 6).
#
# Pré-requisito: container pg-ead criado por tools/executar-docker.sh.
#   1. roda tools/backup.sh dentro do pg-ead ("servidor de produção");
#   2. copia o backup para fora (simula o armazenamento externo);
#   3. sobe um PostgreSQL 16 NOVO e vazio (pg-ead-dr) e roda tools/restore.sh;
#   4. compara a quantidade de linhas das 15 tabelas nos dois servidores;
#   5. roda os três arquivos de testes no servidor restaurado.
# Uso: bash tools/simular-desastre.sh
# ---------------------------------------------------------------------
set -euo pipefail
export MSYS_NO_PATHCONV=1

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
RAIZ_HOST="$(cd "$RAIZ" && (pwd -W 2>/dev/null || pwd))"
TMP="$RAIZ/.backup-ensaio"
PROD=pg-ead
DR=pg-ead-dr

segundos() { date +%s.%N; }

CONTAGEM="SELECT string_agg(t || '=' || n, ' ' ORDER BY t) FROM (
  SELECT 'usuario' t, COUNT(*) n FROM usuario UNION ALL SELECT 'aluno', COUNT(*) FROM aluno
  UNION ALL SELECT 'instrutor', COUNT(*) FROM instrutor UNION ALL SELECT 'categoria', COUNT(*) FROM categoria
  UNION ALL SELECT 'curso', COUNT(*) FROM curso UNION ALL SELECT 'modulo', COUNT(*) FROM modulo
  UNION ALL SELECT 'aula', COUNT(*) FROM aula UNION ALL SELECT 'material', COUNT(*) FROM material
  UNION ALL SELECT 'questionario', COUNT(*) FROM questionario UNION ALL SELECT 'matricula', COUNT(*) FROM matricula
  UNION ALL SELECT 'progresso_aula', COUNT(*) FROM progresso_aula UNION ALL SELECT 'tentativa', COUNT(*) FROM tentativa_questionario
  UNION ALL SELECT 'pagamento', COUNT(*) FROM pagamento UNION ALL SELECT 'certificado', COUNT(*) FROM certificado
  UNION ALL SELECT 'avaliacao', COUNT(*) FROM avaliacao_curso) x"

echo "== 1. backup no servidor de produção ($PROD)"
docker exec "$PROD" mkdir -p /projeto/tools
docker cp "$RAIZ_HOST/tools/backup.sh"  "$PROD:/projeto/tools/"
T0=$(segundos)
docker exec -e DESTINO=/backup "$PROD" bash /projeto/tools/backup.sh
T1=$(segundos)

echo "== 2. cópia do backup para fora do servidor"
rm -rf "$TMP"; mkdir -p "$TMP"
docker cp "$PROD:/backup/diario/." "$(cd "$TMP" && (pwd -W 2>/dev/null || pwd))"
ls -l "$TMP"

echo "== 3. servidor novo ($DR) e restauração"
docker rm -f "$DR" >/dev/null 2>&1 || true
docker run -d --name "$DR" -e POSTGRES_PASSWORD=postgres postgres:16 >/dev/null
until docker exec "$DR" pg_isready -U postgres >/dev/null 2>&1; do sleep 1; done
sleep 2
docker exec "$DR" mkdir -p /restauracao /projeto/tools
docker cp "$(cd "$TMP" && (pwd -W 2>/dev/null || pwd))/." "$DR:/restauracao/"
docker cp "$RAIZ_HOST/tools/restore.sh" "$DR:/projeto/tools/"
docker cp "$RAIZ_HOST/testes" "$DR:/projeto/"
DUMP=$(cd "$TMP" && ls -t plataforma_ead_*.dump | head -1)   # o mais recente
PAPEIS=$(cd "$TMP" && ls -t papeis_*.sql | head -1)
T2=$(segundos)
docker exec "$DR" bash /projeto/tools/restore.sh "/restauracao/$DUMP" "/restauracao/$PAPEIS"
T3=$(segundos)

echo "== 4. comparação das linhas"
A=$(docker exec "$PROD" psql -U postgres -d plataforma_ead -Atc "$CONTAGEM")
B=$(docker exec "$DR"   psql -U postgres -d plataforma_ead -Atc "$CONTAGEM")
echo "produção:   $A"
echo "restaurado: $B"
[ "$A" = "$B" ] && echo "RESULTADO: contagens IGUAIS" || { echo "RESULTADO: contagens DIFERENTES"; exit 1; }
echo "fuso do banco restaurado: $(docker exec "$DR" psql -U postgres -d plataforma_ead -Atc 'SHOW timezone')"

echo "== 5. testes no servidor restaurado"
for teste in $(ls "$RAIZ/testes" | grep -E '\.sql$' | sort); do
  echo "-- $teste"
  docker exec "$DR" psql -U postgres -d plataforma_ead -q -P pager=off -f "/projeto/testes/$teste" | tail -4 | head -3
done

echo
awk -v a="$T0" -v b="$T1" 'BEGIN { printf "Tempo do backup:      %.1f s\n", b - a }'
awk -v a="$T2" -v b="$T3" 'BEGIN { printf "Tempo da restauração: %.1f s\n", b - a }'
docker rm -f "$DR" >/dev/null
rm -rf "$TMP"
