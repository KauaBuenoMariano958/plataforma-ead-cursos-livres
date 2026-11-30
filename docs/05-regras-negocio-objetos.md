# Entrega 5 — Regras de Negócio e Objetos Programáveis

Até a Entrega 4, o banco sabe garantir regras que dependem de **uma linha só**: valor não negativo, status válido, e-mail único, chave estrangeira existente. Mas várias regras do nosso cenário olham para **outras tabelas** ou para **o que a linha era antes**: "só matricula em curso publicado", "só conclui com 100% das aulas", "matrícula cancelada não volta a ficar ativa". Isso uma constraint não consegue verificar.

Nesta entrega essas regras passam para dentro do banco, em **22 objetos programáveis** (5 functions, 5 procedures, 8 triggers e 4 views), escritos em PL/pgSQL do PostgreSQL 16. Todos foram executados de verdade e passaram por **80 testes automatizados** (seção 8), além dos 46 testes da Entrega 4, que continuam passando com os triggers ativos.

> **Atualização feita na Entrega 6:** ao criar os perfis de acesso e medir o banco com o volume de 1 ano, duas views desta entrega foram reescritas (catálogo e progresso), e as functions e duas procedures passaram a ser `SECURITY DEFINER`. As seções abaixo já mostram a versão final; o motivo de cada mudança está na Entrega 6, seções 2.4 e 5.

## 1. Em qual camada cada regra deve ficar

Antes de escrever código, o grupo definiu um critério simples para escolher o mecanismo. Ele evita usar trigger para tudo (o que deixa o banco lento e difícil de entender) e também evita deixar regra importante só na aplicação.

| A regra... | Mecanismo | Exemplo no projeto |
|---|---|---|
| depende só dos valores da própria linha | **CHECK** | nota entre 0 e 10, preço ≥ 0 |
| exige unicidade ou existência de outra linha | **UNIQUE / PK / FK** | e-mail único, matrícula pertence a um aluno |
| depende de **outras tabelas** ou do **valor anterior** da linha | **Trigger** | só matricular em curso publicado; transições de status |
| é um **cálculo** reaproveitado em vários lugares | **Function** | percentual de progresso, "está apto ao certificado?" |
| é uma **operação de vários passos** que deve acontecer toda ou nada | **Procedure** | matricular + gerar pagamento; concluir + emitir certificado |
| é uma **consulta** repetida por telas e relatórios | **View** | catálogo, faturamento mensal |

**Por que no banco e não só na aplicação?** Porque a aplicação não é o único jeito de chegar aos dados: existe script de correção, importação, outro sistema no futuro. Uma regra que vive só no código da aplicação some quando alguém entra pelo `psql`. No banco, ela vale para todo mundo. Em compensação, nem tudo precisa estar no banco: formatação de preço, mensagem para o usuário e e-mail de aviso continuam sendo trabalho da aplicação.

## 2. Regras de negócio e onde cada uma foi aplicada

As regras RN-01 a RN-15 vieram da análise (Entrega 0). A **RN-16** surgiu agora: no modelo lógico o CPF já era opcional "porque aluno que só faz curso gratuito não precisa informar", mas faltava dizer o outro lado, que **curso pago exige CPF** (para a cobrança). A regra RF-06 também ganhou reforço: curso só é publicado se tiver aula.

| Regra | O que diz | Camada | Onde está |
|---|---|---|---|
| RN-01, RN-02 | Curso tem 1 instrutor e 1 categoria | FK NOT NULL | Entrega 4 |
| **RN-03** | Só curso **publicado** aceita matrícula | **Trigger** | `tg_matricula_inserir` |
| RN-04 | Sem duas matrículas não canceladas no mesmo curso | Índice único parcial | Entrega 4 |
| **RN-05** | Status da matrícula e **transições** permitidas | CHECK + **Trigger** | `ck_matricula_status` + `tg_matricula_atualizar` |
| **RN-06** | Gratuito nasce ATIVA; pago só ativa com pagamento aprovado | **Trigger + Procedures** | `tg_matricula_inserir`, `tg_matricula_atualizar`, `tg_pagamento_aprovado`, `sp_matricular_aluno`, `sp_confirmar_pagamento` |
| RN-07 | Valor pago é o do momento da compra | Coluna `pagamento.valor` | `sp_matricular_aluno` grava o preço de hoje |
| **RN-08** | Progresso e tentativas só no curso da matrícula, com matrícula ativa | **Triggers** | `tg_progresso_validar`, `tg_tentativa_validar` |
| **RN-09** | Percentual é calculado, nunca armazenado | **Function + View** | `fn_percentual_progresso`, `vw_progresso_matricula` |
| **RN-10** | Certificado só com 100% das aulas e nota mínima (melhor tentativa) | **Function + Triggers + Procedure** | `fn_matricula_apta_certificado`, `tg_matricula_atualizar`, `tg_certificado_validar`, `sp_emitir_certificado` |
| RN-11 | Um certificado por matrícula, código único | UNIQUE | Entrega 4 |
| **RN-12** | Só avalia quem está ATIVA ou CONCLUIDA | UNIQUE + CHECK + **Trigger** | `tg_avaliacao_validar` |
| RN-13 | E-mail e CPF únicos | UNIQUE | Entrega 4 |
| RN-14 | Curso com matrículas não é apagado | FK RESTRICT | Entrega 4 |
| RN-15 | Ordem única de módulos e aulas | UNIQUE composto | Entrega 4 |
| **RN-16** | Curso pago exige CPF do aluno | **Trigger** | `tg_matricula_inserir` |
| **RF-06** | Curso só é publicado com ao menos 1 aula; data de publicação automática | **Trigger** | `tg_curso_publicar` |
| RF-14 | Validar certificado pelo código | **Function** | `fn_validar_certificado` |
| RNF-07 | LGPD: anonimizar em vez de apagar | **Procedure** | `sp_anonimizar_usuario` |

### 2.1 Ciclo de vida da matrícula

O diagrama mostra o que os triggers de matrícula permitem. Qualquer seta que não aparece aqui é recusada.

```mermaid
stateDiagram-v2
    [*] --> PENDENTE: curso pago
    [*] --> ATIVA: curso gratuito
    PENDENTE --> ATIVA: pagamento APROVADO
    PENDENTE --> CANCELADA: aluno desiste
    ATIVA --> CANCELADA: aluno desiste
    ATIVA --> CONCLUIDA: 100% das aulas + notas (RN-10)
    CONCLUIDA --> [*]
    CANCELADA --> [*]
```

## 3. Visão geral dos objetos

| Tipo | Objeto | Para quê | Script |
|---|---|---|---|
| Function | `fn_total_aulas_curso` | Conta as aulas de um curso | `04_functions.sql` |
| Function | `fn_aulas_concluidas` | Conta as aulas concluídas de uma matrícula | `04_functions.sql` |
| Function | `fn_percentual_progresso` | Percentual de progresso (RN-09) | `04_functions.sql` |
| Function | `fn_matricula_apta_certificado` | Confere o critério de conclusão (RN-10) | `04_functions.sql` |
| Function | `fn_validar_certificado` | Validação pública pelo código (RF-14) | `04_functions.sql` |
| Procedure | `sp_matricular_aluno` | Matrícula + pagamento pendente | `05_procedures.sql` |
| Procedure | `sp_confirmar_pagamento` | Aprova ou recusa um pagamento | `05_procedures.sql` |
| Procedure | `sp_cancelar_matricula` | Cancela uma matrícula | `05_procedures.sql` |
| Procedure | `sp_emitir_certificado` | Conclui a matrícula e emite o certificado | `05_procedures.sql` |
| Procedure | `sp_anonimizar_usuario` | Anonimização para a LGPD | `05_procedures.sql` |
| Trigger | `tg_matricula_inserir` | RN-03, RN-06, RN-16 | `06_triggers.sql` |
| Trigger | `tg_matricula_atualizar` | RN-05, RN-06, RN-10 | `06_triggers.sql` |
| Trigger | `tg_pagamento_aprovado` | RN-06 | `06_triggers.sql` |
| Trigger | `tg_progresso_validar` | RN-08 | `06_triggers.sql` |
| Trigger | `tg_tentativa_validar` | RN-08 | `06_triggers.sql` |
| Trigger | `tg_avaliacao_validar` | RN-12 | `06_triggers.sql` |
| Trigger | `tg_certificado_validar` | RN-10 | `06_triggers.sql` |
| Trigger | `tg_curso_publicar` | RF-06 | `06_triggers.sql` |
| View | `vw_catalogo_cursos` | Catálogo para a vitrine | `07_views.sql` |
| View | `vw_progresso_matricula` | Progresso de cada aluno | `07_views.sql` |
| View | `vw_certificados_emitidos` | Certificados com aluno, curso e instrutor | `07_views.sql` |
| View | `vw_faturamento_mensal` | Faturamento por mês | `07_views.sql` |

**Padrões adotados em todos os objetos:**

- **Nomes:** `fn_` (function), `sp_` (procedure), `tg_` (trigger e a função dele, que têm o mesmo nome), `vw_` (view). Parâmetros começam com `p_` e variáveis locais com `v_`, para nunca confundir com nome de coluna.
- **Mensagens de erro** começam com o código da regra (`RN-03: ...`). Assim o usuário e os testes sabem **qual** regra foi violada.
- **Idempotência:** todos os scripts usam `CREATE OR REPLACE`, então podem ser executados de novo.
- **Quem recusa a referência inexistente é a FK.** Se o trigger encontra uma aula ou matrícula que não existe, ele deixa passar de propósito, para a chave estrangeira devolver o erro certo (`fk_progresso_aula_aula`), em vez de um erro inventado pelo trigger.

---

## 4. Functions

Todas são `STABLE`: só leem dados e, dentro de um mesmo comando, devolvem sempre o mesmo resultado para os mesmos argumentos. Isso permite que o PostgreSQL otimize chamadas repetidas.

Todas também são `SECURITY DEFINER` com `search_path` fixo: rodam com as permissões do dono dos objetos, e não de quem chama. Assim um perfil que só tem acesso às views (o de relatório, Entrega 6) consegue usá-las sem ter acesso às tabelas. Como só leem dados, isso não abre nenhuma brecha de escrita.

### 4.1 `fn_total_aulas_curso`

| Item | Descrição |
|---|---|
| **Objetivo** | Contar quantas aulas um curso possui (somando todos os módulos) |
| **Parâmetros** | `p_id_curso INTEGER` |
| **Retorno** | `INTEGER` (0 se o curso não tem aulas ou não existe) |
| **Funcionamento** | Junta `aula` com `modulo` e conta as linhas do curso |
| **Justificativa** | Essa contagem é usada pelo percentual, pela regra do certificado, pelo trigger de publicação e pelas views. Escrita uma vez, evita a mesma subconsulta em quatro lugares |

<!-- incluir: sql/04_functions.sql#fn_total_aulas_curso -->

**Exemplo:** `SELECT fn_total_aulas_curso(1);` devolve `6`.

### 4.2 `fn_aulas_concluidas`

| Item | Descrição |
|---|---|
| **Objetivo** | Contar quantas aulas do curso o aluno já concluiu naquela matrícula |
| **Parâmetros** | `p_id_matricula INTEGER` |
| **Retorno** | `INTEGER` |
| **Funcionamento** | Parte da matrícula, chega às aulas do **curso dela** e conta as que têm linha em `progresso_aula` |
| **Justificativa** | O trigger de progresso já impede aula de outro curso, mas a função conta só aulas do curso da matrícula de qualquer forma. Se alguém corrigir dados à mão e errar, o percentual não passa de 100% |

<!-- incluir: sql/04_functions.sql#fn_aulas_concluidas -->

### 4.3 `fn_percentual_progresso`

| Item | Descrição |
|---|---|
| **Objetivo** | Calcular o percentual de progresso do aluno no curso (RN-09: o valor é calculado, nunca armazenado) |
| **Parâmetros** | `p_id_matricula INTEGER` |
| **Retorno** | `NUMERIC` entre 0 e 100, com 2 casas. `NULL` se a matrícula não existe; `0` se o curso não tem aulas |
| **Funcionamento** | `aulas concluídas ÷ total de aulas × 100`, arredondado. O caso "curso sem aulas" devolve 0 para evitar divisão por zero |
| **Justificativa** | Guardar o percentual em uma coluna criaria dado redundante que precisaria ser atualizado a cada aula concluída (e poderia ficar errado). Calculando na hora, ele nunca está desatualizado |

<!-- incluir: sql/04_functions.sql#fn_percentual_progresso -->

**Exemplo de uso e resultado:**

<!-- incluir: sql/11_exemplos_objetos.sql#ex_fn_percentual_progresso -->

```
 id_matricula | feitas | total | percentual
--------------+--------+-------+------------
            1 |      6 |     6 |     100.00
            3 |      3 |     6 |      50.00
            9 |      1 |     6 |      16.67
```

### 4.4 `fn_matricula_apta_certificado`

| Item | Descrição |
|---|---|
| **Objetivo** | Dizer se a matrícula já cumpriu o critério de conclusão (RN-10): **todas** as aulas concluídas **e** nota mínima em **todos** os questionários do curso |
| **Parâmetros** | `p_id_matricula INTEGER` |
| **Retorno** | `BOOLEAN` (`false` se a matrícula não existe) |
| **Funcionamento** | 1) compara a contagem de aulas concluídas com o total (e exige que o curso tenha ao menos uma aula); 2) para cada questionário do curso, pega a **melhor** nota do aluno e compara com `nota_minima`. Questionário sem nenhuma tentativa conta como reprovado |
| **Justificativa** | É a regra mais importante do certificado e é usada em três lugares (trigger de conclusão, procedure de emissão e view de progresso). Centralizada aqui, uma mudança de critério é feita em um único ponto |

Duas decisões que valem explicar:

- **Compara contagens, não percentuais.** Com `ROUND`, um curso de 3.000 aulas com 2.999 concluídas daria 100,00% e liberaria o certificado por engano.
- **Vale a melhor tentativa** (`MAX(nota)`). Quem reprovou na primeira e passou na segunda está aprovado, como na vida real. Isso é o que dá sentido a guardar todas as tentativas.

<!-- incluir: sql/04_functions.sql#fn_matricula_apta_certificado -->

**Exemplo de uso e resultado:**

<!-- incluir: sql/11_exemplos_objetos.sql#ex_fn_matricula_apta_certificado -->

```
 id_matricula |  status   | apta
--------------+-----------+------
            1 | CONCLUIDA | t
            3 | ATIVA     | f      (só 3 de 6 aulas)
            8 | CONCLUIDA | t      (curso sem questionário: só as aulas contam)
```

### 4.5 `fn_validar_certificado`

| Item | Descrição |
|---|---|
| **Objetivo** | Permitir a validação pública de um certificado a partir do código (RF-14), como no QR Code impresso no certificado |
| **Parâmetros** | `p_codigo UUID` |
| **Retorno** | Tabela com `aluno`, `curso`, `carga_horaria` e `data_emissao`. **Nenhuma linha** se o código não existe |
| **Funcionamento** | Procura o certificado pelo código e junta matrícula, aluno e curso |
| **Justificativa** | Quem valida o certificado é um terceiro (um empregador, por exemplo) que não deve ter acesso às tabelas. A função devolve **só** o necessário para confirmar a autenticidade: sem e-mail, CPF ou telefone |

<!-- incluir: sql/04_functions.sql#fn_validar_certificado -->

**Exemplo de uso e resultado:**

<!-- incluir: sql/11_exemplos_objetos.sql#ex_fn_validar_certificado -->

```
   aluno   |          curso          | carga_horaria |      data_emissao
-----------+-------------------------+---------------+------------------------
 Ana Souza | SQL do Zero ao Avançado |            20 | 2026-10-11 20:05:00-03
```

---

## 5. Procedures

Uma procedure é chamada com `CALL` e roda **como uma unidade**: se qualquer passo falhar, o PostgreSQL desfaz tudo o que ela já tinha feito. Foi por isso que escolhemos procedures (e não vários comandos soltos na aplicação) para as operações com mais de um passo.

Os parâmetros marcados `INOUT` (`p_id_matricula`, `p_codigo`) devolvem um valor ao chamador. Como o PostgreSQL exige um argumento para eles, na chamada passamos `NULL`.

### 5.1 `sp_matricular_aluno`

| Item | Descrição |
|---|---|
| **Objetivo** | Matricular um aluno em um curso e, se o curso for pago, já registrar o pagamento pendente |
| **Parâmetros** | `p_id_aluno INTEGER`, `p_id_curso INTEGER`, `p_forma_pagamento VARCHAR` (obrigatória só em curso pago; `PIX`, `CARTAO` ou `BOLETO`), `INOUT p_id_matricula INTEGER` (devolve o id criado) |
| **Funcionamento** | 1) lê o preço do curso (com `FOR SHARE`, para o preço não mudar no meio da operação); 2) se o curso é pago e não veio forma de pagamento, recusa; 3) insere a matrícula (o trigger confere RN-03, RN-16 e define o status inicial); 4) se o curso é pago, insere o pagamento `PENDENTE` com o **preço de hoje** (RN-07) |
| **Justificativa** | Matrícula e pagamento precisam nascer juntos. Sem a procedure, uma falha entre os dois comandos deixaria matrícula paga sem registro de cobrança |

<!-- incluir: sql/05_procedures.sql#sp_matricular_aluno -->

**Exemplo de uso e resultado:**

<!-- incluir: sql/11_exemplos_objetos.sql#ex_sp_matricular_aluno -->

```
 id_matricula | status_matricula | valor | forma_pagamento | status_pagamento
--------------+------------------+-------+-----------------+------------------
           11 | PENDENTE         | 99.90 | PIX             | PENDENTE
```

Casos recusados (testados): curso pago sem forma de pagamento; curso em rascunho (`RN-03`); aluno sem CPF em curso pago (`RN-16`); forma de pagamento inválida. Neste último, o `CHECK` do pagamento falha **depois** de a matrícula ser inserida, e o teste confirma que a matrícula também não fica gravada.

### 5.2 `sp_confirmar_pagamento`

| Item | Descrição |
|---|---|
| **Objetivo** | Registrar o retorno da operadora de pagamento: aprovado ou recusado |
| **Parâmetros** | `p_id_pagamento INTEGER`, `p_aprovado BOOLEAN` |
| **Funcionamento** | Trava a linha do pagamento (`FOR UPDATE`) e só aceita pagamento `PENDENTE`. Aprovado: grava `APROVADO` e `data_confirmacao = now()`. Recusado: grava `RECUSADO`, sem data. A ativação da matrícula **não é feita aqui**: quem faz é o trigger `tg_pagamento_aprovado` |
| **Justificativa** | O `FOR UPDATE` impede que duas confirmações simultâneas do mesmo pagamento passem juntas (a segunda espera e então vê que o pagamento já foi processado). Deixar a ativação com o trigger garante que ela aconteça mesmo se alguém aprovar o pagamento por um `UPDATE` direto |

<!-- incluir: sql/05_procedures.sql#sp_confirmar_pagamento -->

**Exemplo de uso e resultado** (continuação do exemplo anterior):

<!-- incluir: sql/11_exemplos_objetos.sql#ex_sp_confirmar_pagamento -->

```
 status_matricula | status_pagamento | tem_data_confirmacao
------------------+------------------+----------------------
 ATIVA            | APROVADO         | t
```

### 5.3 `sp_cancelar_matricula`

| Item | Descrição |
|---|---|
| **Objetivo** | Cancelar uma matrícula pendente ou ativa |
| **Parâmetros** | `p_id_matricula INTEGER` |
| **Funcionamento** | Faz `UPDATE ... SET status = 'CANCELADA'`. Se a matrícula está CONCLUIDA ou já CANCELADA, o trigger recusa (`RN-05`). Os pagamentos continuam no histórico |
| **Justificativa** | Dá à aplicação um ponto de entrada único e com nome claro para cancelar. A regra de quem pode ser cancelado continua no trigger, onde vale para qualquer caminho |

<!-- incluir: sql/05_procedures.sql#sp_cancelar_matricula -->

**Exemplo de uso e resultado:**

<!-- incluir: sql/11_exemplos_objetos.sql#ex_sp_cancelar_matricula -->

```
 id_matricula |  status
--------------+-----------
            5 | CANCELADA
```

### 5.4 `sp_emitir_certificado`

| Item | Descrição |
|---|---|
| **Objetivo** | Concluir a matrícula e emitir o certificado, tudo de uma vez |
| **Parâmetros** | `p_id_matricula INTEGER`, `INOUT p_codigo UUID` (devolve o código de verificação) |
| **Funcionamento** | 1) trava a matrícula; 2) se já está CONCLUIDA, devolve o código do certificado que já existe (chamar duas vezes não duplica nada); 3) se não está ATIVA, ou não está apta segundo `fn_matricula_apta_certificado`, recusa com `RN-10`; 4) caso contrário, muda para CONCLUIDA (o trigger preenche `data_conclusao`) e insere o certificado, que recebe o código UUID automaticamente |
| **Justificativa** | "Concluir" e "emitir" são um passo só do ponto de vista do aluno. Se o certificado falhasse depois de a matrícula virar CONCLUIDA, o aluno ficaria concluído sem certificado, e como CONCLUIDA é um status final, isso não teria volta |

<!-- incluir: sql/05_procedures.sql#sp_emitir_certificado -->

**Exemplo de uso e resultado:**

<!-- incluir: sql/11_exemplos_objetos.sql#ex_sp_emitir_certificado -->

```
  status   | tem_data_conclusao | tem_certificado
-----------+--------------------+-----------------
 CONCLUIDA | t                  | t
```

### 5.5 `sp_anonimizar_usuario`

| Item | Descrição |
|---|---|
| **Objetivo** | Atender ao pedido de exclusão de dados pessoais (LGPD, RNF-07) sem apagar a linha |
| **Parâmetros** | `p_id_usuario INTEGER` |
| **Funcionamento** | Recusa administradores. Cancela as matrículas PENDENTE/ATIVA do usuário (quem sai não continua estudando). Troca nome e e-mail por valores genéricos (`Usuário anonimizado #6`, `anonimo6@anonimizado.invalid`), zera CPF e telefone, troca a senha por um hash de um valor aleatório (ninguém consegue entrar de novo) e marca `ativo = FALSE`. No aluno, mantém só o **ano** de nascimento e apaga a escolaridade. No instrutor, apaga a biografia |
| **Justificativa** | Não dá para dar `DELETE` no usuário: matrículas, pagamentos e certificados dependem dele (RN-14, `ON DELETE RESTRICT`), e pagamentos precisam ser guardados por obrigação fiscal. Anonimizar remove a identificação e preserva o histórico. A data de nascimento é `NOT NULL`, por isso ela é reduzida ao ano em vez de apagada: continua servindo para estatística e não identifica ninguém |

Ponto de atenção que o grupo reconhece: os certificados já emitidos continuam válidos, mas passam a mostrar "Usuário anonimizado" no lugar do nome.

<!-- incluir: sql/05_procedures.sql#sp_anonimizar_usuario -->

**Exemplo de uso e resultado:**

<!-- incluir: sql/11_exemplos_objetos.sql#ex_sp_anonimizar_usuario -->

```
 id_usuario |          nome          |            email             | cpf | telefone | ativo | data_nascimento | escolaridade
------------+------------------------+------------------------------+-----+----------+-------+-----------------+--------------
          6 | Usuário anonimizado #6 | anonimo6@anonimizado.invalid |     |          | f     | 2001-01-01      |
```

---

## 6. Triggers

Cada trigger é formado por duas partes de mesmo nome: a **função** (`CREATE FUNCTION tg_x() RETURNS TRIGGER`), que tem a lógica, e o **`CREATE TRIGGER`**, que liga a função a uma tabela e a um evento. Triggers não têm parâmetros: eles recebem a linha pelas variáveis `NEW` (valor novo) e `OLD` (valor anterior).

**BEFORE ou AFTER?** Os de validação são `BEFORE`: recusam a linha antes de ela ser gravada. Só o de pagamento é `AFTER`, porque precisa que o pagamento já exista (e já tenha passado pelos seus `CHECK`s) para então ativar a matrícula. Todos são `FOR EACH ROW`.

### 6.1 `tg_matricula_inserir`

| Item | Descrição |
|---|---|
| **Tabela / evento** | `matricula` — `BEFORE INSERT` |
| **Regras** | RN-03, RN-06, RN-16 |
| **Funcionamento** | 1) o curso precisa estar PUBLICADO, senão `RN-03`; 2) define o status inicial: **ATIVA** se o preço é 0, **PENDENTE** se é pago. Quem tentar inserir já com outro status recebe `RN-06` (matrícula em curso pago não nasce ATIVA, e nenhuma nasce CONCLUIDA); 3) em curso pago, o aluno precisa ter CPF, senão `RN-16` |
| **Justificativa** | O status inicial **não é escolhido pelo chamador**, é decidido pelo banco. Assim ninguém consegue "pular" o pagamento criando a matrícula direto como ATIVA |

<!-- incluir: sql/06_triggers.sql#tg_matricula_inserir -->

**Exemplos de comandos recusados:**

```
INSERT INTO matricula (id_aluno, id_curso) VALUES (5, 4);
ERROR:  RN-03: o curso 4 está RASCUNHO e não aceita novas matrículas

INSERT INTO matricula (id_aluno, id_curso) VALUES (7, 1);      -- Fernanda não tem CPF
ERROR:  RN-16: curso pago exige CPF cadastrado (aluno 7)

INSERT INTO matricula (id_aluno, id_curso, status) VALUES (8, 1, 'ATIVA');
ERROR:  RN-06: matrícula nova neste curso começa PENDENTE (não pode ser criada como ATIVA)
```

**Caminho feliz:** `INSERT INTO matricula (id_aluno, id_curso) VALUES (8, 2) RETURNING status;` devolve `ATIVA`, porque o curso 2 é gratuito.

### 6.2 `tg_matricula_atualizar`

| Item | Descrição |
|---|---|
| **Tabela / evento** | `matricula` — `BEFORE UPDATE` |
| **Regras** | RN-05, RN-06, RN-10 |
| **Funcionamento** | 1) aluno e curso da matrícula não podem ser trocados (para mudar, cria-se outra matrícula); 2) se o status não mudou, não faz nada; 3) `CONCLUIDA` e `CANCELADA` são finais (`RN-05`); 4) transições permitidas: `PENDENTE→ATIVA` (curso pago exige pagamento aprovado, `RN-06`), `PENDENTE→CANCELADA`, `ATIVA→CANCELADA` e `ATIVA→CONCLUIDA` (exige `fn_matricula_apta_certificado`, `RN-10`, e preenche `data_conclusao` se vier vazia); qualquer outra é recusada |
| **Justificativa** | Uma constraint só vê o valor novo; aqui precisamos comparar com o **anterior**. É esse trigger que garante, por exemplo, que uma matrícula concluída não volte a ficar ativa e que ninguém conclua sem ter feito o curso |

Dois detalhes de implementação: se o status novo for inválido (`'TRANCADA'`), o trigger deixa passar para o `CHECK` recusar com `ck_matricula_status`; e se o status não mudou (por exemplo, alguém altera só `data_conclusao`), também passa, e o `CHECK` `ck_matricula_conclusao` faz seu trabalho.

<!-- incluir: sql/06_triggers.sql#tg_matricula_atualizar -->

**Exemplos de comandos recusados:**

```
UPDATE matricula SET status = 'ATIVA' WHERE id_matricula = 5;          -- boleto não pago
ERROR:  RN-06: curso pago só ativa a matrícula 5 depois de um pagamento aprovado

UPDATE matricula SET status = 'CONCLUIDA' WHERE id_matricula = 3;      -- Caio fez 3 de 6 aulas
ERROR:  RN-10: matrícula 3 não está apta (faltam aulas ou nota mínima em questionário)

UPDATE matricula SET status = 'ATIVA', data_conclusao = NULL WHERE id_matricula = 1;
ERROR:  RN-05: matrícula 1 está CONCLUIDA e esse status é final

UPDATE matricula SET id_curso = 2 WHERE id_matricula = 3;
ERROR:  Matrícula 3: aluno e curso não podem ser alterados (crie outra matrícula)
```

### 6.3 `tg_pagamento_aprovado`

| Item | Descrição |
|---|---|
| **Tabela / evento** | `pagamento` — `AFTER INSERT OR UPDATE OF status`, só quando o novo status é `APROVADO` (cláusula `WHEN`) |
| **Regra** | RN-06 |
| **Funcionamento** | Muda a matrícula do pagamento de `PENDENTE` para `ATIVA`. O filtro `AND status = 'PENDENTE'` faz com que um pagamento aprovado **depois** de a matrícula ser cancelada não a reative |
| **Justificativa** | A ativação acontece sozinha, por qualquer caminho que aprove o pagamento (procedure, `UPDATE` manual, carga de dados). Como o `AFTER` roda depois dos `CHECK`s, um pagamento aprovado sem data de confirmação continua sendo barrado por `ck_pagamento_confirmacao` antes de ativar qualquer coisa |

<!-- incluir: sql/06_triggers.sql#tg_pagamento_aprovado -->

**Exemplo:** antes do `UPDATE` que aprova o pagamento 4, a matrícula 5 está `PENDENTE`; depois, está `ATIVA`.

### 6.4 `tg_progresso_validar`

| Item | Descrição |
|---|---|
| **Tabela / evento** | `progresso_aula` — `BEFORE INSERT OR UPDATE` |
| **Regra** | RN-08 |
| **Funcionamento** | A aula precisa pertencer ao curso da matrícula, e a matrícula precisa estar ATIVA |
| **Justificativa** | A FK sozinha aceitaria o aluno de SQL "concluindo" uma aula de Python, porque as duas matrículas e aulas existem. Também impede registrar progresso em matrícula pendente (não paga) ou já cancelada |

<!-- incluir: sql/06_triggers.sql#tg_progresso_validar -->

```
INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3, 7);   -- aula 7 é de Python
ERROR:  RN-08: a aula 7 não pertence ao curso da matrícula 3

INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (5, 11);  -- matrícula 5 ainda pendente
ERROR:  RN-08: a matrícula 5 está PENDENTE e só matrícula ATIVA registra progresso
```

### 6.5 `tg_tentativa_validar`

| Item | Descrição |
|---|---|
| **Tabela / evento** | `tentativa_questionario` — `BEFORE INSERT OR UPDATE` |
| **Regra** | RN-08 (mesma ideia, aplicada aos questionários) |
| **Funcionamento** | O questionário precisa ser de um módulo do curso da matrícula, e a matrícula precisa estar ATIVA |
| **Justificativa** | Sem isso, uma nota de outro curso poderia ser usada para liberar o certificado |

<!-- incluir: sql/06_triggers.sql#tg_tentativa_validar -->

```
INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 3, 5);
ERROR:  RN-08: o questionário 3 não pertence ao curso da matrícula 3
```

### 6.6 `tg_avaliacao_validar`

| Item | Descrição |
|---|---|
| **Tabela / evento** | `avaliacao_curso` — `BEFORE INSERT` |
| **Regra** | RN-12 |
| **Funcionamento** | Só matrícula ATIVA ou CONCLUIDA pode avaliar o curso. A unicidade (uma avaliação por matrícula) e a nota de 1 a 5 continuam nas constraints |
| **Justificativa** | Evita avaliação de quem nunca teve acesso ao curso (matrícula não paga) ou desistiu |

<!-- incluir: sql/06_triggers.sql#tg_avaliacao_validar -->

```
INSERT INTO avaliacao_curso (id_matricula, nota) VALUES (5, 5);
ERROR:  RN-12: a matrícula 5 está PENDENTE e não pode avaliar o curso
```

### 6.7 `tg_certificado_validar`

| Item | Descrição |
|---|---|
| **Tabela / evento** | `certificado` — `BEFORE INSERT` |
| **Regra** | RN-10 |
| **Funcionamento** | Só matrícula CONCLUIDA recebe certificado |
| **Justificativa** | A conclusão já exigiu 100% das aulas e as notas (trigger `tg_matricula_atualizar`), então aqui basta olhar o status. **Não** repetimos `fn_matricula_apta_certificado`: se o instrutor acrescentar uma aula depois, quem já concluiu não pode perder o direito ao certificado |

<!-- incluir: sql/06_triggers.sql#tg_certificado_validar -->

```
INSERT INTO certificado (id_matricula) VALUES (3);
ERROR:  RN-10: a matrícula 3 está ATIVA e só matrícula CONCLUIDA recebe certificado
```

### 6.8 `tg_curso_publicar`

| Item | Descrição |
|---|---|
| **Tabela / evento** | `curso` — `BEFORE INSERT OR UPDATE` |
| **Regra** | RF-06 |
| **Funcionamento** | Só age quando o curso **passa a** `PUBLICADO` (se já estava publicado, não confere de novo). Nesse momento exige ao menos uma aula e, se `data_publicacao` estiver vazia, preenche com `now()` |
| **Justificativa** | Impede vitrine com curso vazio. Preencher a data automaticamente também elimina o erro de publicar sem data (`ck_curso_publicacao`) |

<!-- incluir: sql/06_triggers.sql#tg_curso_publicar -->

```
-- curso novo, ainda sem módulos
UPDATE curso SET status = 'PUBLICADO' WHERE titulo = 'Curso vazio';
ERROR:  RF-06: o curso 6 não tem nenhuma aula e não pode ser publicado

-- curso 4 tem aula: publica e preenche a data
UPDATE curso SET status = 'PUBLICADO' WHERE id_curso = 4 RETURNING status, data_publicacao IS NOT NULL;
 status    | tem_data
-----------+----------
 PUBLICADO | t
```

---

## 7. Views

As views guardam **consultas**, não dados. A aplicação (e, na Entrega 6, os perfis de acesso) passa a usar `SELECT` nelas sem conhecer os joins. **Nenhuma view expõe e-mail, CPF, telefone ou senha**; é por elas que um perfil de relatório poderá ler informação sem ter acesso à tabela `usuario`.

### 7.1 `vw_catalogo_cursos`

| Item | Descrição |
|---|---|
| **Objetivo** | Vitrine: cursos PUBLICADOS com categoria, instrutor, preço, nível, quantidade de aulas, minutos de conteúdo e média das avaliações |
| **Funcionamento** | Junta `curso`, `categoria` e `usuario` (instrutor). A quantidade de aulas e a média vêm de duas subconsultas agrupadas por curso (`GROUP BY id_curso`), ligadas ao curso com `LEFT JOIN` |
| **Justificativa** | Juntar aulas e avaliações no mesmo `GROUP BY` multiplicaria as linhas (cada avaliação contaria uma vez por aula) e a média sairia errada. Separadas, cada agregado é calculado isolado e **uma vez só** para todos os cursos. (A primeira versão usava `LEFT JOIN LATERAL`, que recalculava tudo para cada curso: 411 ms no volume de 1 ano, contra 27 ms agora; ver Entrega 6, seção 5.) Curso sem avaliação continua aparecendo, com média `NULL` e quantidade 0 |

<!-- incluir: sql/07_views.sql#vw_catalogo_cursos -->

<!-- incluir: sql/11_exemplos_objetos.sql#ex_vw_catalogo_cursos -->

```
 id_curso |              titulo              |   categoria    |  instrutor   | preco | gratuito | qtd_aulas | media_avaliacoes
----------+----------------------------------+----------------+--------------+-------+----------+-----------+------------------
        3 | Excel para o Mercado de Trabalho | Produtividade  | Diego Santos | 59.90 | f        |         4 |             3.00
        2 | Python para Iniciantes           | Programação    | Bia Melo     |  0.00 | t        |         4 |             4.00
        1 | SQL do Zero ao Avançado          | Banco de Dados | Rui Lima     | 99.90 | f        |         6 |             5.00
```

O curso de Git (arquivado) e o de Modelagem (rascunho) não aparecem, como esperado.

### 7.2 `vw_progresso_matricula`

| Item | Descrição |
|---|---|
| **Objetivo** | Painel do aluno e do instrutor: aulas concluídas, total, percentual e se a matrícula já está **pronta para certificado** |
| **Funcionamento** | Para cada matrícula ATIVA ou CONCLUIDA, conta o total de aulas do curso e as aulas concluídas (pelo índice da PK de `progresso_aula`) e calcula o percentual com a mesma fórmula de `fn_percentual_progresso`. `pronta_para_certificado` chama `fn_matricula_apta_certificado` só para matrícula **ATIVA** com 100% das aulas (as CONCLUIDAS já receberam o certificado) |
| **Justificativa** | A regra do certificado continua só na função (RN-10). As contagens ficaram na própria view porque chamar as funções linha a linha levava 9 s no relatório completo com o volume de 1 ano, e agora leva 0,2 s (Entrega 6, seção 5). Dois testes comparam a view com as funções em **todas** as matrículas, para garantir que os números não divergem. A coluna extra mostra à plataforma quem está esperando certificado |

<!-- incluir: sql/07_views.sql#vw_progresso_matricula -->

<!-- incluir: sql/11_exemplos_objetos.sql#ex_vw_progresso_matricula -->

```
     aluno      |              curso               |  status   | aulas_concluidas | total_aulas | percentual | pronta_para_certificado
----------------+----------------------------------+-----------+------------------+-------------+------------+-------------------------
 Ana Souza      | SQL do Zero ao Avançado          | CONCLUIDA |                6 |           6 |     100.00 | f
 Fernanda Alves | Python para Iniciantes           | CONCLUIDA |                4 |           4 |     100.00 | f
 Igor Martins   | Excel para o Mercado de Trabalho | CONCLUIDA |                4 |           4 |     100.00 | f
 Julia Rocha    | Introdução ao Git                | ATIVA     |                2 |           2 |     100.00 | t
 Ana Souza      | Python para Iniciantes           | ATIVA     |                2 |           4 |      50.00 | f
 Caio Reis      | SQL do Zero ao Avançado          | ATIVA     |                3 |           6 |      50.00 | f
 Helena Costa   | Python para Iniciantes           | ATIVA     |                1 |           4 |      25.00 | f
 Bia Melo       | SQL do Zero ao Avançado          | ATIVA     |                1 |           6 |      16.67 | f
```

A Julia aparece como `pronta_para_certificado = t`: ela cumpriu o curso de Git, mas ninguém chamou `sp_emitir_certificado` ainda. É o caso que a view foi pensada para encontrar.

### 7.3 `vw_certificados_emitidos`

| Item | Descrição |
|---|---|
| **Objetivo** | Lista de certificados com código, aluno, curso, instrutor, carga horária e data |
| **Funcionamento** | Junta `certificado`, `matricula`, `curso` e `usuario` duas vezes (aluno e instrutor, com apelidos diferentes) |
| **Justificativa** | Atende relatórios e a área do aluno ("meus certificados") sem repetir o join de quatro tabelas |

<!-- incluir: sql/07_views.sql#vw_certificados_emitidos -->

<!-- incluir: sql/11_exemplos_objetos.sql#ex_vw_certificados_emitidos -->

```
     aluno      |              curso               |  instrutor   | carga_horaria | emitido_em
----------------+----------------------------------+--------------+---------------+------------
 Fernanda Alves | Python para Iniciantes           | Bia Melo     |            12 | 2026-10-09
 Ana Souza      | SQL do Zero ao Avançado          | Rui Lima     |            20 | 2026-10-11
 Igor Martins   | Excel para o Mercado de Trabalho | Diego Santos |            10 | 2026-10-24
```

### 7.4 `vw_faturamento_mensal`

| Item | Descrição |
|---|---|
| **Objetivo** | Faturamento por mês: quantidade de pagamentos aprovados, soma e ticket médio (RF-16) |
| **Funcionamento** | Considera **só** pagamentos `APROVADO` e agrupa pelo mês da `data_confirmacao`, no fuso de São Paulo |
| **Justificativa** | Pagamento pendente ou recusado não é receita. O fuso é escrito na própria view (`AT TIME ZONE`) para um pagamento às 22h do dia 31 não cair no mês seguinte caso a sessão use UTC |

<!-- incluir: sql/07_views.sql#vw_faturamento_mensal -->

<!-- incluir: sql/11_exemplos_objetos.sql#ex_vw_faturamento_mensal -->

```
    mes     | pagamentos | faturamento | ticket_medio
------------+------------+-------------+--------------
 2026-10-01 |          5 |      399.50 |        79.90
 2026-11-01 |          1 |       29.90 |        29.90
```

O resultado é o mesmo da consulta C06 da Entrega 4, agora disponível como view.

---

## 8. Testes

O arquivo `testes/testes_regras.sql` tem **80 testes** de três tipos:

| Tipo | Como funciona | Quantidade |
|---|---|---|
| `deve_falhar` | Tenta violar a regra e confere se o erro cita a regra certa (`RN-03`, `RN-16`...) | 31 |
| `deve_aceitar` | Executa o caminho feliz e confere que o banco aceita | 6 |
| `deve_ser` | Faz um preparo e compara o resultado de uma consulta com o valor esperado | 43 |

Cada teste roda dentro de uma transação desfeita ao final; o arquivo todo termina em `ROLLBACK`, então nada é gravado.

| Grupo | Testes | Exemplos |
|---|---|---|
| Functions | 15 | 3 de 6 aulas = 50%; melhor tentativa (5,00 e depois 8,00) aprova; nota 6,50 contra mínimo 7,00 reprova; matrícula inexistente |
| Trigger de matrícula (insert) | 8 | curso em rascunho/arquivado; gratuito nasce ATIVA, pago nasce PENDENTE; aluno sem CPF |
| Trigger de matrícula (update) | 9 | CONCLUIDA e CANCELADA finais; ATIVA não volta a PENDENTE; concluir sem estar apto; trocar o curso |
| Trigger de pagamento | 3 | aprovado ativa; recusado não ativa; aprovado em matrícula cancelada não reativa |
| Progresso, tentativa, avaliação, certificado, curso | 14 | aula de outro curso; matrícula pendente/cancelada; publicar curso sem aula |
| Procedures | 21 | atomicidade da matrícula; pagamento já processado; certificado idempotente; anonimização |
| Views | 10 | só cursos publicados; view de progresso igual às funções em todas as matrículas; Julia pronta para certificado; faturamento de outubro e novembro |

**Resultado:**

```
 testes_ok | testes_falhos | total
-----------+---------------+-------
        80 |             0 |    80
```

Os 46 testes de constraints da Entrega 4 também foram executados **com os triggers ativos** e continuam passando. Quatro deles precisaram trocar o comando usado (a regra testada é a mesma), porque agora um trigger recusa antes da constraint. Exemplo: o teste da chave primária composta de `progresso_aula` usava a matrícula 1, que está concluída; com o trigger, o erro seria `RN-08`, e não `pk_progresso_aula`. Passou a usar a matrícula 3, que está ativa.

## 9. Limitações conhecidas

O grupo preferiu registrar o que **não** foi feito, em vez de deixar parecer que está coberto:

1. **O valor do pagamento não é comparado com o preço do curso por trigger.** A procedure `sp_matricular_aluno` grava o preço correto, mas um `INSERT` manual poderia gravar outro valor. Um trigger resolveria, ao custo de impedir parcelamentos ou descontos futuros; como não há essa regra no escopo, não foi incluído.
2. **Pagamento aprovado depois do cancelamento** fica registrado, mas a matrícula não é reativada. O reembolso ou a reativação seriam decisões de negócio fora do escopo.
3. **Certificado não é revogado** se o curso ganhar aulas depois da conclusão (decisão explicada em `tg_certificado_validar`).
4. **Triggers por linha deixam cargas grandes mais lentas.** Para a carga inicial de milhares de linhas, o caminho seria desativar os triggers (`ALTER TABLE ... DISABLE TRIGGER`) durante a carga e conferir os dados depois. Não é necessário no volume do projeto.
5. **Três procedures usam as permissões de quem as chama** (`sp_matricular_aluno`, `sp_confirmar_pagamento` e `sp_emitir_certificado`): só a aplicação as executa, e ela já tem as permissões necessárias. `sp_cancelar_matricula` e `sp_anonimizar_usuario` são `SECURITY DEFINER`, porque o perfil de suporte as executa sem ter `UPDATE` nas tabelas (Entrega 6).

## 10. Verificação de consistência

| Conferência | Resultado |
|---|---|
| Nenhuma tabela ou coluna foi criada ou alterada nesta entrega: catálogo continua com 15 tabelas e 80 colunas | ✅ |
| As 62 constraints do catálogo + o índice único parcial `ux_matricula_aluno_curso_ativa` continuam sendo os 63 nomes do dicionário | ✅ |
| Todas as regras RN-01 a RN-15 da Entrega 0 têm camada definida; a RN-16 foi acrescentada em `docs/00` | ✅ |
| Seed da Entrega 4 executa sem erro com os triggers ativos (o `UPDATE` de ativação passa a não alterar nada) e também sem eles | ✅ |
| 46 testes da Entrega 4 + 80 desta entrega passam em PostgreSQL 16.16 limpo | ✅ |
| Catálogo tem 5 functions `fn_`, 5 procedures, 8 triggers e 4 views, os mesmos 22 objetos documentados | ✅ |
| Apenas sintaxe PostgreSQL (RNF-01) | ✅ |

---

## Apêndice A — Script `04_functions.sql`

<!-- incluir: sql/04_functions.sql -->

## Apêndice B — Script `05_procedures.sql`

<!-- incluir: sql/05_procedures.sql -->

## Apêndice C — Script `06_triggers.sql`

<!-- incluir: sql/06_triggers.sql -->

## Apêndice D — Script `07_views.sql`

<!-- incluir: sql/07_views.sql -->

## Apêndice E — Script `11_exemplos_objetos.sql`

<!-- incluir: sql/11_exemplos_objetos.sql -->

## Apêndice F — Script `testes/testes_regras.sql`

<!-- incluir: testes/testes_regras.sql -->
