# Entrega 4 — Modelo Físico

Nesta entrega o modelo lógico (Entrega 2) e o dicionário de dados (Entrega 3) viram **scripts SQL executáveis no PostgreSQL 16**. Além de criar as tabelas, os scripts populam o banco com dados fictícios e trazem consultas que demonstram o funcionamento da plataforma.

Todos os scripts foram **executados de verdade** em um PostgreSQL 16.16 limpo, sem nenhum erro, e passaram por **46 testes automatizados** (seção 7).

## 1. Organização dos scripts

Os scripts ficam na pasta `sql/` e são numerados na ordem de execução:

| Script | Conteúdo | Entrega |
|---|---|---|
| `01_create_database.sql` | Cria o banco `plataforma_ead` (UTF-8) e define o fuso horário | 4 |
| `02_create_tables.sql` | Extensão `pgcrypto` e as 15 tabelas com PK, NOT NULL, DEFAULT, UNIQUE e CHECK | 4 |
| `03_constraints_indices.sql` | Chaves estrangeiras (via `ALTER TABLE`), índice único parcial e índices de desempenho | 4 |
| `04_functions.sql`, `05_procedures.sql`, `06_triggers.sql`, `07_views.sql` | Functions, procedures, triggers e views (detalhados na [Entrega 5](05-regras-negocio-objetos.md)) | 5 |
| `08_roles_permissoes.sql` | Perfis de acesso | 6 |
| `09_inserts_teste.sql` | Dados fictícios | 4 |
| `10_consultas_exemplo.sql` | 13 consultas de demonstração | 4 |
| `11_exemplos_objetos.sql` | Exemplo de uso de cada objeto da Entrega 5 (termina em `ROLLBACK`) | 5 |
| `99_drop_all.sql` | Remove views, procedures, funções e tabelas (para recomeçar os testes) | 4 |

Os testes ficam na pasta `testes/`: `testes_constraints.sql` (Entrega 4, descrito na seção 7) e `testes_regras.sql` (Entrega 5).

**Por que separar as FKs (script 03) das tabelas (script 02)?** Com as tabelas criadas primeiro, a ordem dos `CREATE TABLE` deixa de importar, porque nenhuma tabela referencia outra que ainda não existe. Além disso, o script 03 reúne num só lugar **todas** as regras de integridade referencial, o que facilita conferir com a seção 4 da Entrega 2. Essa separação também é o uso de `ALTER TABLE` pedido no enunciado.

## 2. Como executar

### Opção A — psql (terminal)

```bash
psql -U postgres -f sql/01_create_database.sql
psql -U postgres -d plataforma_ead -f sql/02_create_tables.sql
psql -U postgres -d plataforma_ead -f sql/03_constraints_indices.sql
psql -U postgres -d plataforma_ead -f sql/09_inserts_teste.sql
psql -U postgres -d plataforma_ead -f sql/10_consultas_exemplo.sql
psql -U postgres -d plataforma_ead -f testes/testes_constraints.sql
```

### Opção B — pgAdmin ou DBeaver

1. Conectado ao banco `postgres`, abrir e executar o `01_create_database.sql`.
2. Abrir uma nova janela de consulta **conectada ao banco `plataforma_ead`**.
3. Executar os demais scripts na ordem numérica.

### Opção C — Docker (ambiente descartável, usado pelo grupo nos testes)

```bash
bash tools/executar-docker.sh
```

O script cria um container `postgres:16`, executa todos os scripts na ordem e roda os testes. No final, o banco fica disponível em `localhost:5432` (usuário `postgres`, senha `postgres`).

## 3. Decisões de implementação

### 3.1 Constraints nomeadas

Todas as 63 constraints têm o nome definido no dicionário de dados (`pk_`, `fk_`, `uq_`, `ck_`, `ux_`). Sem nome, o PostgreSQL gera algo como `curso_check2`, e a mensagem de erro não diz qual regra foi violada. Com nome, o erro já explica o problema:

```
ERROR: new row for relation "matricula" violates check constraint "ck_matricula_status"
```

### 3.2 CHECKs que relacionam duas colunas

Três regras dependem de mais de uma coluna e foram implementadas com `CHECK` de tabela:

| Constraint | Expressão | Significado |
|---|---|---|
| `ck_curso_publicacao` | `status <> 'PUBLICADO' OR data_publicacao IS NOT NULL` | Curso publicado precisa ter data de publicação |
| `ck_matricula_conclusao` | `(status = 'CONCLUIDA') = (data_conclusao IS NOT NULL)` | Data de conclusão existe **se e somente se** a matrícula está concluída |
| `ck_pagamento_confirmacao` | `status <> 'APROVADO' OR data_confirmacao IS NOT NULL` | Pagamento aprovado precisa ter data de confirmação |

A expressão da matrícula compara dois valores booleanos. Ela é verdadeira quando os dois lados são iguais: concluída **e** com data, ou não concluída **e** sem data. Assim, uma única constraint cobre os dois sentidos da regra.

### 3.3 Índice único parcial (RN-04)

```sql
CREATE UNIQUE INDEX ux_matricula_aluno_curso_ativa
    ON matricula (id_aluno, id_curso)
    WHERE status <> 'CANCELADA';
```

Um `UNIQUE (id_aluno, id_curso)` comum impediria a rematrícula (decisão D-06). O índice parcial só considera as matrículas **não canceladas**. O aluno pode ter várias matrículas canceladas no mesmo curso, mas apenas uma em andamento. Os testes 30 e 31 (seção 7) comprovam os dois comportamentos.

### 3.4 Índices de desempenho

O PostgreSQL cria índice automaticamente para `PRIMARY KEY` e `UNIQUE`, mas **não para chaves estrangeiras**. Sem esse índice, cada JOIN pela FK e cada verificação de `RESTRICT`/`CASCADE` precisa percorrer a tabela filha inteira.

| Índice | Motivo |
|---|---|
| `ix_curso_instrutor`, `ix_curso_categoria` | Cursos de um instrutor / de uma categoria (catálogo) |
| `ix_material_aula`, `ix_questionario_modulo` | Montar a página da aula e do módulo |
| `ix_matricula_aluno` | "Meus cursos" do aluno, incluindo matrículas canceladas, que o índice parcial não cobre |
| `ix_matricula_curso` | Alunos de um curso; contagem de vendas |
| `ix_progresso_aula_aula` | Verificação do RESTRICT ao apagar uma aula |
| `ix_tentativa_matricula_questionario` | Melhor nota de uma matrícula em um questionário (regra do certificado) |
| `ix_tentativa_questionario` | Verificação do RESTRICT ao apagar um questionário |
| `ix_pagamento_matricula` | Pagamentos de uma matrícula |
| `ix_curso_status` | Filtrar cursos publicados no catálogo |
| `ix_pagamento_data_confirmacao` (parcial, só aprovados) | Relatório de faturamento por período |

Algumas FKs **não** ganharam índice próprio porque já são a primeira coluna de uma PK ou UNIQUE, cujo índice serve para elas. Por exemplo, `modulo.id_curso` está coberta por `uq_modulo_curso_ordem (id_curso, ordem)`, e `progresso_aula.id_matricula` pela PK `(id_matricula, id_aula)`. Criar índice repetido só ocuparia disco e deixaria os INSERTs mais lentos.

> Com a pequena quantidade de dados de teste, o PostgreSQL pode preferir ler a tabela inteira em vez de usar o índice. Os índices passam a fazer diferença conforme a base cresce (ver planejamento de capacidade, Entrega 6).

### 3.5 Senhas com bcrypt (RNF-05)

A extensão `pgcrypto` gera o hash na inserção e confere a senha no login, sem que a senha em texto seja armazenada:

```sql
-- cadastro
INSERT INTO usuario (nome, email, senha_hash) VALUES ('Ana', 'ana@email.com', crypt('Senha@123', gen_salt('bf', 8)));
-- login: só retorna linha se a senha estiver correta
SELECT id_usuario FROM usuario WHERE email = 'ana@email.com' AND senha_hash = crypt('Senha@123', senha_hash);
```

O bcrypt inclui um "sal" aleatório em cada hash. Por isso, dois usuários com a mesma senha têm hashes diferentes.

### 3.6 Fuso horário

As colunas `TIMESTAMPTZ` guardam o instante em UTC. O comando `ALTER DATABASE plataforma_ead SET timezone TO 'America/Sao_Paulo'` faz as datas serem exibidas e interpretadas no horário de Brasília. Durante os testes, sem essa configuração, uma matrícula feita às 22h do dia 15/10 aparecia como 16/10, porque o servidor estava em UTC.

## 4. Dados de teste

O script `09_inserts_teste.sql` cria um cenário pequeno, mas que passa por **todas** as regras do sistema:

| Item | Quantidade |
|---|---|
| Usuários | 11 (1 administradora, 3 instrutores, 8 alunos; a Bia é instrutora e aluna) |
| Categorias | 4 (Design sem nenhum curso, para testar LEFT JOIN) |
| Cursos | 5 (3 publicados, 1 em rascunho, 1 arquivado; 1 gratuito) |
| Módulos / aulas / materiais / questionários | 8 / 18 / 6 / 3 |
| Matrículas | 10 |
| Pagamentos | 8 (6 aprovados, 1 recusado, 1 pendente) |
| Progresso / tentativas | 23 aulas concluídas / 5 tentativas |
| Certificados / avaliações | 3 / 4 |

**O que cada matrícula demonstra:**

| # | Aluno — Curso | Situação demonstrada |
|---|---|---|
| 1 | Ana — SQL | Curso pago, concluído; reprovou num questionário e passou na 2ª tentativa; certificado emitido |
| 2 | Ana — Python | Curso gratuito: ativa sem pagamento; 50% de progresso |
| 3 | Caio — SQL | Cartão recusado e depois PIX aprovado (1:N com pagamento) |
| 4 | Fernanda — Python | Concluiu curso gratuito; aluna sem CPF (CPF opcional) |
| 5 | Gustavo — Excel | Boleto não pago: matrícula continua PENDENTE |
| 6 | Helena — Python | Aluna menor de idade (LGPD) |
| 7 e 8 | Igor — Excel | Cancelou e se **rematriculou** (índice parcial); concluiu na 2ª matrícula |
| 9 | Bia — SQL | Instrutora estudando um curso de outro instrutor (especialização sobreposta) |
| 10 | Julia — Git | Curso **arquivado** depois da compra: ela continua com acesso |

Outras situações incluídas: o curso "Modelagem de Dados na Prática" continua em **rascunho** (fora do catálogo), e o preço do Excel sobe de R$ 49,90 para R$ 59,90 **depois** das vendas. Isso mostra que o valor pago fica preservado (RN-07).

Os dados respeitam o fluxo real da plataforma: o curso nasce em rascunho, recebe conteúdo e só então é publicado; a matrícula nasce PENDENTE e só fica ATIVA depois do pagamento aprovado (ou direto, se o curso é gratuito). Por isso o mesmo script continua funcionando com os triggers da Entrega 5 ativos: isso foi conferido executando tudo em um PostgreSQL 16 limpo. O script também funciona **sem** os triggers (só com os scripts 01 a 03), que é o cenário desta entrega: o `UPDATE` que ativa as matrículas faz o trabalho. Com os triggers ativos, a ativação já aconteceu sozinha e esse `UPDATE` não altera nenhuma linha.

## 5. Consultas de demonstração

O script `10_consultas_exemplo.sql` tem 13 consultas:

| # | Consulta | Requisito | Recurso SQL usado |
|---|---|---|---|
| C01 | Catálogo de cursos publicados | RF-03, RF-06 | JOIN, LEFT JOIN, GROUP BY, CASE |
| C02 | Grade do curso (módulos e aulas em ordem) | RF-04 | JOIN, ORDER BY composto |
| C03 | Percentual de progresso de cada matrícula | RF-10, RN-09 | Subconsultas correlacionadas, NULLIF |
| C04 | Melhor nota por questionário e situação | RF-12, RN-10 | MAX, GROUP BY, CASE |
| C05 | Validação de certificado pelo código | RF-14 | JOIN de 4 tabelas |
| C06 | Faturamento mensal | RF-16 | date_trunc, SUM, filtro por status |
| C07 | Média de avaliações por curso | RF-15, RF-16 | LEFT JOIN, AVG, NULLS LAST |
| C08 | Cursos mais vendidos | RF-16 | COUNT, GROUP BY |
| C09 | Histórico de matrículas de um aluno | D-06 | Subconsulta por e-mail |
| C10 | Valor pago × preço atual | RN-07 | JOIN |
| C11 | Cursos publicados por categoria (inclusive vazias) | RF-02 | LEFT JOIN com condição no ON |
| C12 | Alunos menores de idade | LGPD | age(), INTERVAL |
| C13 | Login com conferência de senha | RNF-05 | crypt() |

### Resultados obtidos (execução real)

**C03 — Progresso por matrícula**

| id_matricula | aluno | curso | status | concluídas | total | % |
|---|---|---|---|---|---|---|
| 1 | Ana Souza | SQL do Zero ao Avançado | CONCLUIDA | 6 | 6 | 100.0 |
| 4 | Fernanda Alves | Python para Iniciantes | CONCLUIDA | 4 | 4 | 100.0 |
| 8 | Igor Martins | Excel para o Mercado de Trabalho | CONCLUIDA | 4 | 4 | 100.0 |
| 10 | Julia Rocha | Introdução ao Git | ATIVA | 2 | 2 | 100.0 |
| 2 | Ana Souza | Python para Iniciantes | ATIVA | 2 | 4 | 50.0 |
| 3 | Caio Reis | SQL do Zero ao Avançado | ATIVA | 3 | 6 | 50.0 |
| 6 | Helena Costa | Python para Iniciantes | ATIVA | 1 | 4 | 25.0 |
| 9 | Bia Melo | SQL do Zero ao Avançado | ATIVA | 1 | 6 | 16.7 |

A Julia tem 100% das aulas, mas a matrícula continua ATIVA porque o certificado ainda não foi solicitado. Na Entrega 5, a view `vw_progresso_matricula` mostra esse caso como `pronta_para_certificado` e a procedure `sp_emitir_certificado` é que muda o status para CONCLUIDA.

**C04 — Melhor nota por questionário**

| aluno | questionário | mínima | tentativas | melhor nota | situação |
|---|---|---|---|---|---|
| Ana Souza | Avaliação — Consultas avançadas | 7.00 | 2 | 8.00 | Aprovado |
| Ana Souza | Avaliação — Fundamentos de SQL | 6.00 | 1 | 7.50 | Aprovado |
| Caio Reis | Avaliação — Fundamentos de SQL | 6.00 | 1 | 6.00 | Aprovado |
| Fernanda Alves | Avaliação — Controle de fluxo | 6.00 | 1 | 9.00 | Aprovado |

**C06 — Faturamento mensal**

| mês | pagamentos | faturamento |
|---|---|---|
| 10/2026 | 5 | 399.50 |
| 11/2026 | 1 | 29.90 |

O pagamento recusado do Caio e o boleto pendente do Gustavo não entram na soma.

**C09 — Histórico do Igor (rematrícula)**

| id_matricula | curso | data | status | conclusão |
|---|---|---|---|---|
| 7 | Excel para o Mercado de Trabalho | 2026-10-15 | CANCELADA | — |
| 8 | Excel para o Mercado de Trabalho | 2026-10-20 | CONCLUIDA | 2026-10-24 |

**C10 — Valor pago × preço atual**

| curso | preço atual | valor pago | pago em |
|---|---|---|---|
| Excel para o Mercado de Trabalho | 59.90 | 49.90 | 2026-10-15 |
| Excel para o Mercado de Trabalho | 59.90 | 49.90 | 2026-10-20 |

**C11 — Cursos publicados por categoria**

| categoria | cursos publicados |
|---|---|
| Banco de Dados | 1 |
| Produtividade | 1 |
| Programação | 1 |
| Design | 0 |

Programação tem 2 cursos, mas o de Git está arquivado. Banco de Dados também tem 2, mas o de Modelagem está em rascunho.

## 6. Exemplo: a mesma regra em várias camadas

A regra "uma matrícula só pode ser concluída com data de conclusão" mostra como o modelo físico implementa o que foi decidido nas entregas anteriores:

| Entrega | Onde a regra aparece |
|---|---|
| 1 — Conceitual | Atributos `status` e `data_conclusao` de MATRICULA |
| 2 — Lógico | "CHECK: preenchida se e somente se status = 'CONCLUIDA'" |
| 3 — Dicionário | Constraint `ck_matricula_conclusao` |
| 4 — Físico | `CONSTRAINT ck_matricula_conclusao CHECK ((status = 'CONCLUIDA') = (data_conclusao IS NOT NULL))` |
| 4 — Teste | Testes 34 e 35: o banco recusa os dois casos inválidos |

## 7. Testes

O arquivo `testes/testes_constraints.sql` tem **46 testes**. Cada teste tenta **violar** uma regra e confere se o banco recusou **com a constraint certa**. Não basta dar erro: precisa ser o erro esperado. Também há testes de comandos que **devem** ser aceitos, como vários usuários sem CPF, a rematrícula e a exclusão em cascata de um curso em rascunho.

Tudo roda dentro de uma transação desfeita no final (`ROLLBACK`), então os testes não alteram os dados.

As regras que dependem de trigger (ativação da matrícula, transições de status, certificado etc.) ficam em outro arquivo, `testes/testes_regras.sql`, com 80 testes descritos na Entrega 5. Quando os triggers entraram, quatro testes deste arquivo precisaram trocar o comando de teste (por exemplo, usar a matrícula 3 em vez da 1 no teste da chave composta, porque a matrícula 1 já está concluída e o trigger recusaria antes da PK). A regra testada continua a mesma.

| Grupo | Testes | Exemplos |
|---|---|---|
| Usuário | 6 | E-mail e CPF duplicados, CPF com pontuação, id informado manualmente |
| Aluno / Instrutor | 4 | Nascimento no futuro, escolaridade inválida, apagar usuário com aluno |
| Categoria / Curso | 10 | Preço negativo, curso sem categoria, publicado sem data, apagar curso com alunos |
| Conteúdo | 9 | Ordem repetida, tipo inválido, CASCADE em rascunho, RESTRICT bloqueando cascata |
| Matrícula | 6 | Duplicada, rematrícula permitida, status inválido, conclusão sem data |
| Progresso / Tentativa | 3 | Mesma aula concluída duas vezes, nota acima de 10 |
| Pagamento | 4 | Valor zero, forma inválida, aprovado sem data |
| Certificado / Avaliação | 4 | Segundo certificado, código repetido, nota fora de 1 a 5 |

**Resultado da execução:**

```
 testes_ok | testes_falhos | total
-----------+---------------+-------
        46 |             0 |    46
```

Trecho da saída detalhada:

```
 id | resultado | teste                                                       | esperado                       | obtido
----+-----------+-------------------------------------------------------------+--------------------------------+--------------------------------
 28 | OK        | CASCADE: apagar curso em rascunho sem alunos leva módulos…  | aceitar                        | aceito
 29 | OK        | RESTRICT bloqueia a cascata: módulo com aulas já concluídas | fk_progresso_aula_aula         | fk_progresso_aula_aula
 30 | OK        | RN-04 Matrícula duplicada (não cancelada) no mesmo curso    | ux_matricula_aluno_curso_ativa | ux_matricula_aluno_curso_ativa
 31 | OK        | D-06 Rematrícula permitida quando a anterior está cancelada | aceitar                        | aceito
```

## 8. Verificação de consistência

A conferência foi feita **consultando o catálogo do próprio PostgreSQL** depois da execução, e não apenas lendo os scripts:

| Verificação | Resultado |
|---|---|
| Tabelas criadas × modelo lógico | ✅ 15 × 15 |
| Colunas criadas × dicionário | ✅ 80 × 80 (`information_schema.columns`) |
| Nomes das constraints × dicionário | ✅ 63 × 63, nenhuma faltando ou sobrando (`pg_constraint`) |
| Ações ON DELETE × Entrega 2, seção 4 | ✅ CASCADE só na árvore de conteúdo |
| Tipos de dados × Entrega 2 | ✅ |
| Scripts executam sem erro em banco limpo | ✅ PostgreSQL 16.16 |
| Testes | ✅ 46 de 46 |

---

## Apêndice A — `01_create_database.sql`

<!-- incluir: sql/01_create_database.sql -->

## Apêndice B — `02_create_tables.sql`

<!-- incluir: sql/02_create_tables.sql -->

## Apêndice C — `03_constraints_indices.sql`

<!-- incluir: sql/03_constraints_indices.sql -->

## Apêndice D — `09_inserts_teste.sql`

<!-- incluir: sql/09_inserts_teste.sql -->

## Apêndice E — `10_consultas_exemplo.sql`

<!-- incluir: sql/10_consultas_exemplo.sql -->
