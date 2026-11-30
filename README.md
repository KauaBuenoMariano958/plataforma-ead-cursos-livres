# Plataforma EaD — Cursos Livres

Projeto final da disciplina de **Banco de Dados** — Tecnologia em Análise e Desenvolvimento de Sistemas.
Professor: Wagner · Entrega: 02/12/2026

Repositório: <https://github.com/KauaBuenoMariano958/plataforma-ead-cursos-livres>

## Objetivo

Projetar e implementar o banco de dados de uma plataforma de ensino a distância voltada a **cursos livres**: catálogo de cursos organizados em módulos e aulas, matrículas, pagamentos, acompanhamento de progresso, questionários, certificados e avaliações dos cursos.

## Tecnologias

- PostgreSQL 16
- pgAdmin 4 ou DBeaver
- brModelo e Mermaid (diagramas)
- Git e GitHub

## Organização

```
docs/        documentação das entregas (00 a 07)
diagramas/   fontes Mermaid (.mmd) dos diagramas
sql/         scripts numerados na ordem de execução
testes/      testes de constraints, de regras de negócio e de permissões
tools/       execução no Docker, backup, restauração, ensaio de desastre, volume e medição
infra/       exemplos de postgresql.conf e pg_hba.conf do servidor de produção
entregas/    PDFs e pacotes enviados no Teams
```

## Andamento

| Entrega | Documento | Status |
|---|---|---|
| Análise e escopo | [docs/00-analise-escopo.md](docs/00-analise-escopo.md) | ✅ |
| 1 — Modelo Conceitual | [docs/01-modelo-conceitual.md](docs/01-modelo-conceitual.md) | ✅ |
| 2 — Modelo Lógico e Normalização | [docs/02-modelo-logico-normalizacao.md](docs/02-modelo-logico-normalizacao.md) | ✅ |
| 3 — Dicionário de Dados | [docs/03-dicionario-de-dados.md](docs/03-dicionario-de-dados.md) | ✅ |
| 4 — Modelo Físico | [docs/04-modelo-fisico.md](docs/04-modelo-fisico.md) | ✅ |
| 5 — Regras de Negócio e Objetos | [docs/05-regras-negocio-objetos.md](docs/05-regras-negocio-objetos.md) | ✅ |
| 6 — Infraestrutura e DBA | [docs/06-infraestrutura-dba.md](docs/06-infraestrutura-dba.md) | ✅ |
| 7 — Versionamento | [docs/07-versionamento.md](docs/07-versionamento.md) | ✅ |

Cada entrega tem uma tag (`entrega-1` a `entrega-7`). Para ver o projeto como estava numa entrega: `git switch --detach entrega-4`.

## Como executar

**Com Docker** (cria um PostgreSQL 16 descartável, executa tudo e roda os testes):

```bash
bash tools/executar-docker.sh
```

**Com PostgreSQL instalado** (psql):

```bash
psql -U postgres -f sql/01_create_database.sql
for f in sql/0[2-9]_*.sql sql/1[01]_*.sql; do psql -U postgres -d plataforma_ead -f "$f"; done
psql -U postgres -d plataforma_ead -f testes/testes_constraints.sql
psql -U postgres -d plataforma_ead -f testes/testes_permissoes.sql
psql -U postgres -d plataforma_ead -f testes/testes_regras.sql
```

**Ensaio de desastre** (backup → servidor novo → restauração → testes), depois do comando acima:

```bash
bash tools/simular-desastre.sh
```

No pgAdmin/DBeaver: execute o `01` conectado ao banco `postgres` e os demais, em ordem, conectado ao banco `plataforma_ead`. Detalhes em [docs/04-modelo-fisico.md](docs/04-modelo-fisico.md).

## Como contribuir

1. Crie uma branch: `git switch -c entrega-N/assunto` (ou `correcao/assunto`).
2. Commits no padrão Conventional Commits: `feat(sql): ...`, `fix: ...`, `docs(entrega-3): ...`.
3. Rode `bash tools/executar-docker.sh` e confira se todos os testes passam.
4. Abra um pull request para a `main` e peça a revisão de outro integrante. O modelo do PR traz o checklist de consistência entre as entregas.

Regra principal: **tabela ou coluna nunca muda em um lugar só**. MER, modelo lógico, dicionário e scripts mudam no mesmo pull request. Detalhes em [docs/07-versionamento.md](docs/07-versionamento.md).

## Integrantes

**Grupo CaroninhaGold**

- Kauã Bueno Mariano
- Murillo Catto
- Murilo Ferreira
