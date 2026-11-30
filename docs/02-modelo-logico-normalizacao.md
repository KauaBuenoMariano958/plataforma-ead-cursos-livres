# Entrega 2 — Modelo Lógico e Normalização

Nesta entrega o MER da Entrega 1 vira um **modelo relacional**: cada entidade vira tabela, cada relacionamento vira chave estrangeira ou tabela associativa, e cada atributo ganha tipo de dado e restrições. No fim, demonstramos que o resultado está na **3ª Forma Normal**.

## 1. Convenções adotadas

| Item | Padrão | Exemplo |
|---|---|---|
| Nome de tabela | `snake_case`, minúsculo, singular | `tentativa_questionario` |
| Chave primária | `id_<tabela>` | `id_curso` |
| Chave estrangeira | Mesmo nome da PK referenciada | `matricula.id_curso` → `curso.id_curso` |
| Exceção de FK | Quando a FK aponta para uma especialização, o nome indica o **papel** | `curso.id_instrutor` → `instrutor.id_usuario` |
| Identificadores | `INTEGER GENERATED ALWAYS AS IDENTITY` | — |
| Valores monetários | `NUMERIC(10,2)` | `preco`, `valor` |
| Notas | `NUMERIC(4,2)` (0,00 a 10,00) | `nota_minima` |
| Data e hora | `TIMESTAMPTZ` (com fuso horário) | `data_matricula` |
| Data sem hora | `DATE` | `data_nascimento` |
| Domínios fechados (status, tipo, nível) | `VARCHAR` + `CHECK` | `status IN ('ATIVA', …)` |

**Por que essas escolhas:**

- **`IDENTITY` em vez de `SERIAL`.** É o padrão SQL atual, e o `GENERATED ALWAYS` impede que alguém insira um id "na mão" e cause conflito com a sequência.
- **`NUMERIC` para dinheiro.** `FLOAT` e `REAL` guardam aproximações binárias (0,1 + 0,2 ≠ 0,3), o que é inaceitável para valores financeiros. O tipo `MONEY` do PostgreSQL depende da configuração de moeda do servidor, então também foi descartado.
- **`TIMESTAMPTZ`.** A plataforma é online e pode ter alunos em fusos diferentes. O PostgreSQL guarda o instante em UTC e converte na leitura.
- **`VARCHAR` + `CHECK` em vez de `ENUM`.** O efeito é o mesmo (só aceita valores válidos), mas adicionar um novo status é um simples `ALTER TABLE` na constraint, e a sintaxe é SQL padrão.

## 2. Regras de mapeamento MER → relacional

| Situação no MER | Regra aplicada | Onde aconteceu |
|---|---|---|
| Entidade forte | Vira tabela com PK própria | `usuario`, `categoria`, `curso` |
| Especialização (1:1) | A tabela filha usa a **PK do pai como sua PK e FK ao mesmo tempo** | `aluno.id_usuario`, `instrutor.id_usuario` |
| Relacionamento 1:N | A FK fica na tabela do lado **N** | `curso.id_categoria`, `modulo.id_curso` |
| Relacionamento 1:1 (0,1) | FK no lado opcional, com `UNIQUE` | `certificado.id_matricula`, `avaliacao_curso.id_matricula` |
| Relacionamento N:N | Vira **tabela associativa** com as duas FKs | `matricula`, `progresso_aula`, `tentativa_questionario` |
| Atributo do relacionamento | Vai para a tabela associativa | `progresso_aula.data_conclusao`, `tentativa_questionario.nota` |

## 3. Tabelas

Legenda: **PK** chave primária · **FK** chave estrangeira · **NN** NOT NULL · **UQ** UNIQUE.

### 3.1 `usuario`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_usuario | INTEGER | **PK**, IDENTITY |
| nome | VARCHAR(100) | NN |
| email | VARCHAR(150) | NN, **UQ** |
| cpf | CHAR(11) | **UQ**, CHECK (só dígitos) |
| senha_hash | VARCHAR(100) | NN |
| telefone | VARCHAR(20) | — |
| administrador | BOOLEAN | NN, DEFAULT FALSE |
| ativo | BOOLEAN | NN, DEFAULT TRUE |
| data_cadastro | TIMESTAMPTZ | NN, DEFAULT now() |

- `cpf` é **opcional** (permite nulo) por **minimização de dados (LGPD)**: um aluno que só faz cursos gratuitos não precisa informar CPF. Quando informado, não pode se repetir. No PostgreSQL, `UNIQUE` aceita vários nulos.
- `cpf` é `CHAR(11)` porque tem tamanho fixo e é guardado sem pontuação. Ele é texto, e não número, porque CPF pode começar com zero e não se faz conta com ele.
- `senha_hash` guarda o resultado do bcrypt (60 caracteres). A senha em texto nunca é armazenada.

### 3.2 `aluno`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_usuario | INTEGER | **PK**, **FK** → usuario |
| data_nascimento | DATE | NN, CHECK (≤ data atual) |
| escolaridade | VARCHAR(20) | CHECK IN ('FUNDAMENTAL', 'MEDIO', 'SUPERIOR', 'POS_GRADUACAO') |

### 3.3 `instrutor`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_usuario | INTEGER | **PK**, **FK** → usuario |
| area_atuacao | VARCHAR(100) | NN |
| biografia | TEXT | — |

### 3.4 `categoria`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_categoria | INTEGER | **PK**, IDENTITY |
| nome | VARCHAR(60) | NN, **UQ** |
| descricao | VARCHAR(255) | — |

### 3.5 `curso`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_curso | INTEGER | **PK**, IDENTITY |
| id_instrutor | INTEGER | NN, **FK** → instrutor(id_usuario) |
| id_categoria | INTEGER | NN, **FK** → categoria |
| titulo | VARCHAR(150) | NN |
| descricao | TEXT | NN |
| preco | NUMERIC(10,2) | NN, DEFAULT 0, CHECK (≥ 0) |
| carga_horaria | SMALLINT | NN, CHECK (> 0) — em horas |
| nivel | VARCHAR(13) | NN, CHECK IN ('INICIANTE', 'INTERMEDIARIO', 'AVANCADO') |
| status | VARCHAR(9) | NN, DEFAULT 'RASCUNHO', CHECK IN ('RASCUNHO', 'PUBLICADO', 'ARQUIVADO') |
| data_criacao | TIMESTAMPTZ | NN, DEFAULT now() |
| data_publicacao | TIMESTAMPTZ | CHECK: obrigatória quando status = 'PUBLICADO' |

### 3.6 `modulo`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_modulo | INTEGER | **PK**, IDENTITY |
| id_curso | INTEGER | NN, **FK** → curso |
| titulo | VARCHAR(150) | NN |
| descricao | VARCHAR(500) | — |
| ordem | SMALLINT | NN, CHECK (> 0) |
| | | **UQ** (id_curso, ordem) |

### 3.7 `aula`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_aula | INTEGER | **PK**, IDENTITY |
| id_modulo | INTEGER | NN, **FK** → modulo |
| titulo | VARCHAR(150) | NN |
| tipo | VARCHAR(5) | NN, CHECK IN ('VIDEO', 'TEXTO') |
| url_conteudo | VARCHAR(500) | NN |
| duracao_minutos | SMALLINT | NN, CHECK (> 0) |
| ordem | SMALLINT | NN, CHECK (> 0) |
| | | **UQ** (id_modulo, ordem) |

### 3.8 `material`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_material | INTEGER | **PK**, IDENTITY |
| id_aula | INTEGER | NN, **FK** → aula |
| titulo | VARCHAR(150) | NN |
| tipo | VARCHAR(7) | NN, CHECK IN ('PDF', 'LINK', 'ARQUIVO') |
| url | VARCHAR(500) | NN |

### 3.9 `questionario`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_questionario | INTEGER | **PK**, IDENTITY |
| id_modulo | INTEGER | NN, **FK** → modulo |
| titulo | VARCHAR(150) | NN |
| nota_minima | NUMERIC(4,2) | NN, DEFAULT 6.00, CHECK (0 a 10) |

### 3.10 `matricula` (associativa: aluno × curso)

| Coluna | Tipo | Restrições |
|---|---|---|
| id_matricula | INTEGER | **PK**, IDENTITY |
| id_aluno | INTEGER | NN, **FK** → aluno(id_usuario) |
| id_curso | INTEGER | NN, **FK** → curso |
| data_matricula | TIMESTAMPTZ | NN, DEFAULT now() |
| status | VARCHAR(9) | NN, DEFAULT 'PENDENTE', CHECK IN ('PENDENTE', 'ATIVA', 'CONCLUIDA', 'CANCELADA') |
| data_conclusao | TIMESTAMPTZ | CHECK: preenchida **se e somente se** status = 'CONCLUIDA' |
| | | **UQ parcial** (id_aluno, id_curso) quando status ≠ 'CANCELADA' — RN-04 |

A matrícula tem **PK própria**, e não a composta (id_aluno, id_curso). A decisão D-06 permite rematrícula: o mesmo par aluno+curso pode se repetir ao longo do tempo, então ele não identifica a linha. A regra "não pode haver duas matrículas não canceladas ao mesmo tempo" é garantida por um **índice único parcial**, que só considera as linhas com status diferente de CANCELADA. Esse recurso é do PostgreSQL e será criado na Entrega 4.

### 3.11 `progresso_aula` (associativa: matrícula × aula)

| Coluna | Tipo | Restrições |
|---|---|---|
| id_matricula | INTEGER | **PK**, **FK** → matricula |
| id_aula | INTEGER | **PK**, **FK** → aula |
| data_conclusao | TIMESTAMPTZ | NN, DEFAULT now() |

Aqui a **PK é composta**. Uma aula só pode ser concluída uma vez por matrícula, então o par (id_matricula, id_aula) identifica o registro sozinho e evita duplicidade sem precisar de outra constraint.

### 3.12 `tentativa_questionario` (associativa: matrícula × questionário)

| Coluna | Tipo | Restrições |
|---|---|---|
| id_tentativa | INTEGER | **PK**, IDENTITY |
| id_matricula | INTEGER | NN, **FK** → matricula |
| id_questionario | INTEGER | NN, **FK** → questionario |
| nota | NUMERIC(4,2) | NN, CHECK (0 a 10) |
| data_tentativa | TIMESTAMPTZ | NN, DEFAULT now() |

Ao contrário do progresso, aqui o par (matrícula, questionário) **se repete**, porque o aluno pode refazer o questionário. Por isso a tabela precisa de PK própria.

### 3.13 `pagamento`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_pagamento | INTEGER | **PK**, IDENTITY |
| id_matricula | INTEGER | NN, **FK** → matricula |
| valor | NUMERIC(10,2) | NN, CHECK (> 0) |
| forma_pagamento | VARCHAR(6) | NN, CHECK IN ('PIX', 'CARTAO', 'BOLETO') |
| status | VARCHAR(8) | NN, DEFAULT 'PENDENTE', CHECK IN ('PENDENTE', 'APROVADO', 'RECUSADO') |
| data_criacao | TIMESTAMPTZ | NN, DEFAULT now() |
| data_confirmacao | TIMESTAMPTZ | CHECK: obrigatória quando status = 'APROVADO' |

### 3.14 `certificado`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_certificado | INTEGER | **PK**, IDENTITY |
| id_matricula | INTEGER | NN, **UQ**, **FK** → matricula |
| codigo_verificacao | UUID | NN, **UQ**, DEFAULT gen_random_uuid() |
| data_emissao | TIMESTAMPTZ | NN, DEFAULT now() |

- O `UNIQUE` em `id_matricula` transforma a FK em relacionamento **1:1**: no máximo um certificado por matrícula (RN-11).
- `codigo_verificacao` é um **UUID**, um código aleatório de 128 bits. Com um número sequencial, qualquer pessoa poderia "chutar" códigos de certificados de outros alunos. Com UUID isso é inviável.

### 3.15 `avaliacao_curso`

| Coluna | Tipo | Restrições |
|---|---|---|
| id_avaliacao | INTEGER | **PK**, IDENTITY |
| id_matricula | INTEGER | NN, **UQ**, **FK** → matricula |
| nota | SMALLINT | NN, CHECK (1 a 5) |
| comentario | VARCHAR(1000) | — |
| data_avaliacao | TIMESTAMPTZ | NN, DEFAULT now() |

## 4. Integridade referencial (ações das FKs)

| FK | ON DELETE | Motivo |
|---|---|---|
| aluno.id_usuario, instrutor.id_usuario | RESTRICT | Usuário não é apagado, é desativado ou anonimizado (LGPD) |
| curso.id_instrutor, curso.id_categoria | RESTRICT | Não pode sobrar curso sem instrutor ou sem categoria |
| modulo.id_curso, aula.id_modulo, material.id_aula, questionario.id_modulo | **CASCADE** | É a "árvore de conteúdo": apagar um módulo de um curso em rascunho deve levar junto as aulas e os materiais dele |
| matricula.id_aluno, matricula.id_curso | RESTRICT | Matrícula é histórico comercial e não pode sumir |
| Todas as FKs de progresso_aula, tentativa_questionario, pagamento, certificado e avaliacao_curso | RESTRICT | Histórico do aluno e financeiro |

**Como CASCADE e RESTRICT trabalham juntos:** um curso em rascunho, sem alunos, pode ter módulos e aulas apagados livremente. Se a aula já tem progresso de algum aluno, o RESTRICT de `progresso_aula.id_aula` **bloqueia** a cascata e o banco recusa a exclusão. Ou seja, o conteúdo só é apagável enquanto ninguém o usou. Depois disso, o caminho é arquivar o curso (RN-14).

Em todas as FKs, `ON UPDATE` fica no padrão (NO ACTION), porque as PKs são geradas pelo banco e nunca mudam.

## 5. Diagrama lógico

Fonte editável: [`diagramas/modelo-logico.mmd`](../diagramas/modelo-logico.mmd).

```mermaid
erDiagram
    usuario ||--o| aluno : "id_usuario"
    usuario ||--o| instrutor : "id_usuario"
    instrutor ||--o{ curso : "id_instrutor"
    categoria ||--o{ curso : "id_categoria"
    curso ||--o{ modulo : "id_curso"
    modulo ||--o{ aula : "id_modulo"
    aula ||--o{ material : "id_aula"
    modulo ||--o{ questionario : "id_modulo"
    aluno ||--o{ matricula : "id_aluno"
    curso ||--o{ matricula : "id_curso"
    matricula ||--o{ progresso_aula : "id_matricula"
    aula ||--o{ progresso_aula : "id_aula"
    matricula ||--o{ tentativa_questionario : "id_matricula"
    questionario ||--o{ tentativa_questionario : "id_questionario"
    matricula ||--o{ pagamento : "id_matricula"
    matricula ||--o| certificado : "id_matricula"
    matricula ||--o| avaliacao_curso : "id_matricula"

    usuario {
        INTEGER id_usuario PK
        VARCHAR_100 nome
        VARCHAR_150 email UK
        CHAR_11 cpf UK
        VARCHAR_100 senha_hash
        VARCHAR_20 telefone
        BOOLEAN administrador
        BOOLEAN ativo
        TIMESTAMPTZ data_cadastro
    }
    aluno {
        INTEGER id_usuario PK,FK
        DATE data_nascimento
        VARCHAR_20 escolaridade
    }
    instrutor {
        INTEGER id_usuario PK,FK
        VARCHAR_100 area_atuacao
        TEXT biografia
    }
    categoria {
        INTEGER id_categoria PK
        VARCHAR_60 nome UK
        VARCHAR_255 descricao
    }
    curso {
        INTEGER id_curso PK
        INTEGER id_instrutor FK
        INTEGER id_categoria FK
        VARCHAR_150 titulo
        TEXT descricao
        NUMERIC_10_2 preco
        SMALLINT carga_horaria
        VARCHAR_13 nivel
        VARCHAR_9 status
        TIMESTAMPTZ data_criacao
        TIMESTAMPTZ data_publicacao
    }
    modulo {
        INTEGER id_modulo PK
        INTEGER id_curso FK
        VARCHAR_150 titulo
        VARCHAR_500 descricao
        SMALLINT ordem
    }
    aula {
        INTEGER id_aula PK
        INTEGER id_modulo FK
        VARCHAR_150 titulo
        VARCHAR_5 tipo
        VARCHAR_500 url_conteudo
        SMALLINT duracao_minutos
        SMALLINT ordem
    }
    material {
        INTEGER id_material PK
        INTEGER id_aula FK
        VARCHAR_150 titulo
        VARCHAR_7 tipo
        VARCHAR_500 url
    }
    questionario {
        INTEGER id_questionario PK
        INTEGER id_modulo FK
        VARCHAR_150 titulo
        NUMERIC_4_2 nota_minima
    }
    matricula {
        INTEGER id_matricula PK
        INTEGER id_aluno FK
        INTEGER id_curso FK
        TIMESTAMPTZ data_matricula
        VARCHAR_9 status
        TIMESTAMPTZ data_conclusao
    }
    progresso_aula {
        INTEGER id_matricula PK,FK
        INTEGER id_aula PK,FK
        TIMESTAMPTZ data_conclusao
    }
    tentativa_questionario {
        INTEGER id_tentativa PK
        INTEGER id_matricula FK
        INTEGER id_questionario FK
        NUMERIC_4_2 nota
        TIMESTAMPTZ data_tentativa
    }
    pagamento {
        INTEGER id_pagamento PK
        INTEGER id_matricula FK
        NUMERIC_10_2 valor
        VARCHAR_6 forma_pagamento
        VARCHAR_8 status
        TIMESTAMPTZ data_criacao
        TIMESTAMPTZ data_confirmacao
    }
    certificado {
        INTEGER id_certificado PK
        INTEGER id_matricula FK,UK
        UUID codigo_verificacao UK
        TIMESTAMPTZ data_emissao
    }
    avaliacao_curso {
        INTEGER id_avaliacao PK
        INTEGER id_matricula FK,UK
        SMALLINT nota
        VARCHAR_1000 comentario
        TIMESTAMPTZ data_avaliacao
    }
```

> O Mermaid não aceita parênteses e vírgulas no tipo, por isso `VARCHAR(100)` aparece como `VARCHAR_100` no diagrama. Os tipos corretos são os das tabelas da seção 3.

## 6. Normalização

Para mostrar que o modelo está normalizado, partimos do jeito "ingênuo" de controlar matrículas: **uma única planilha**, como muita plataforma pequena começa. Em seguida aplicamos as formas normais passo a passo. O resultado precisa bater com as tabelas da seção 3.

### 6.0 Ponto de partida — tabela não normalizada (0FN)

**CONTROLE_MATRICULAS**

| aluno_email | aluno_nome | aluno_telefones | curso_titulo | categoria | categoria_descricao | instrutor_email | instrutor_nome | preco | data_matricula | status | aulas_concluidas |
|---|---|---|---|---|---|---|---|---|---|---|---|
| ana@ex.com | Ana Souza | 11 91111-1111; 11 3333-3333 | SQL do Zero | Banco de Dados | Cursos de BD | rui@ex.com | Rui Lima | 99,90 | 01/11/2026 | ATIVA | Aula 1 (02/11), Aula 2 (03/11) |
| ana@ex.com | Ana Souza | 11 91111-1111; 11 3333-3333 | Python Básico | Programação | Cursos de programação | bia@ex.com | Bia Melo | 0,00 | 05/11/2026 | ATIVA | Aula 1 (05/11) |
| caio@ex.com | Caio Reis | 21 92222-2222 | SQL do Zero | Banco de Dados | Cursos de BD | rui@ex.com | Rui Lima | 99,90 | 10/11/2026 | ATIVA | — |

Problemas visíveis:

- **Anomalia de atualização:** se o Rui mudar de nome, é preciso alterar todas as linhas de todos os cursos dele. Se esquecer uma, o banco fica com dois nomes para a mesma pessoa.
- **Anomalia de inserção:** não dá para cadastrar um curso novo antes de alguém se matricular nele, porque não existe linha sem aluno.
- **Anomalia de exclusão:** se o Caio cancelar e a linha for apagada, e ele for o único aluno de um curso, perdemos o próprio cadastro do curso.

### 6.1 Primeira Forma Normal (1FN)

> **Regra:** todos os atributos devem ser **atômicos** (um valor só por célula) e não pode haver grupos repetidos.

Violações encontradas:

| Coluna | Problema | Solução |
|---|---|---|
| `aluno_telefones` | Vários telefones na mesma célula | O sistema passa a guardar **um** telefone de contato (decisão de escopo). Se fossem vários, criaríamos a tabela `telefone_usuario` |
| `aulas_concluidas` | Lista de aulas e datas dentro de uma célula (grupo repetido) | Cada aula concluída vira **uma linha**, com `aula` e `data_conclusao` em colunas separadas |

Resultado em 1FN (cada linha = uma aula concluída em uma matrícula):

| aluno_email | aluno_nome | aluno_telefone | curso_titulo | categoria | categoria_descricao | instrutor_email | instrutor_nome | preco | data_matricula | status | aula | data_conclusao |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| ana@ex.com | Ana Souza | 11 91111-1111 | SQL do Zero | Banco de Dados | Cursos de BD | rui@ex.com | Rui Lima | 99,90 | 01/11/2026 | ATIVA | Aula 1 | 02/11/2026 |
| ana@ex.com | Ana Souza | 11 91111-1111 | SQL do Zero | Banco de Dados | Cursos de BD | rui@ex.com | Rui Lima | 99,90 | 01/11/2026 | ATIVA | Aula 2 | 03/11/2026 |
| ana@ex.com | Ana Souza | 11 91111-1111 | Python Básico | Programação | Cursos de programação | bia@ex.com | Bia Melo | 0,00 | 05/11/2026 | ATIVA | Aula 1 | 05/11/2026 |

**Chave da tabela em 1FN:** {aluno_email, curso_titulo, aula}.

Agora a tabela é atômica, mas a **redundância piorou**: os dados da Ana e do curso SQL do Zero aparecem repetidos em cada aula concluída. É isso que a 2FN resolve.

### 6.2 Segunda Forma Normal (2FN)

> **Regra:** estar na 1FN e todo atributo não chave deve depender da **chave inteira**, e não de apenas parte dela (sem **dependência parcial**).

Analisando as dependências funcionais (→ = "determina"):

| Dependência | Tipo |
|---|---|
| aluno_email → aluno_nome, aluno_telefone | **Parcial**: depende só de parte da chave |
| curso_titulo → categoria, categoria_descricao, instrutor_email, instrutor_nome, preco | **Parcial** |
| {aluno_email, curso_titulo} → data_matricula, status | **Parcial**: não depende da aula |
| {aluno_email, curso_titulo, aula} → data_conclusao | **Total**: depende da chave inteira ✅ |

Cada grupo de dependência parcial vira uma tabela, e cada tabela ganha um identificador próprio:

| Tabela | Chave | Atributos |
|---|---|---|
| ALUNO | id_aluno | email, nome, telefone |
| CURSO | id_curso | titulo, categoria, categoria_descricao, instrutor_email, instrutor_nome, preco |
| MATRICULA | id_matricula (FK id_aluno, id_curso) | data_matricula, status |
| PROGRESSO_AULA | {id_matricula, id_aula} | data_conclusao |

Agora o nome da Ana existe uma vez só, e os dados de matrícula não se repetem por aula. Mas a tabela CURSO ainda tem um problema.

### 6.3 Terceira Forma Normal (3FN)

> **Regra:** estar na 2FN e nenhum atributo não chave pode depender de **outro atributo não chave** (sem **dependência transitiva**).

Na tabela CURSO da etapa anterior:

| Dependência transitiva | Explicação |
|---|---|
| id_curso → categoria → categoria_descricao | A descrição pertence à **categoria**, não ao curso. Ela se repete em todos os cursos da mesma categoria |
| id_curso → instrutor_email → instrutor_nome | O nome pertence ao **instrutor**, não ao curso. Ele se repete em todos os cursos do instrutor |

Solução: separar CATEGORIA e INSTRUTOR, deixando em CURSO apenas as FKs.

| Tabela | Chave | Atributos |
|---|---|---|
| CATEGORIA | id_categoria | nome, descricao |
| INSTRUTOR | id_instrutor | email, nome |
| CURSO | id_curso | titulo, preco, **id_categoria (FK)**, **id_instrutor (FK)** |

Por fim, ALUNO e INSTRUTOR têm os mesmos atributos (nome, e-mail, telefone), e a mesma pessoa pode ser os dois. Na planilha original, a Bia teria que ser cadastrada duas vezes se também fosse aluna. Para eliminar essa última redundância, os dados comuns sobem para **USUARIO**, e ALUNO e INSTRUTOR guardam apenas o que é específico de cada um. Essa é exatamente a generalização definida no MER.

### 6.4 Resultado e conferência

O processo chegou às mesmas tabelas da seção 3. As demais (módulo, material, questionário, tentativa, pagamento, certificado, avaliação) não estavam na planilha, mas foram verificadas com as mesmas regras:

| Tabela | 1FN | 2FN | 3FN | Observação |
|---|---|---|---|---|
| usuario | ✅ | ✅ | ✅ | PK simples: não existe dependência parcial. `email` e `cpf` são chaves candidatas, então dependências a partir deles não violam a 3FN |
| aluno, instrutor | ✅ | ✅ | ✅ | Só atributos do próprio papel |
| categoria | ✅ | ✅ | ✅ | |
| curso | ✅ | ✅ | ✅ | Categoria e instrutor só por FK |
| modulo, aula, material, questionario | ✅ | ✅ | ✅ | Cada item guarda só a FK do pai imediato. `aula` **não** guarda `id_curso`, que seria transitivo via módulo |
| matricula | ✅ | ✅ | ✅ | |
| progresso_aula | ✅ | ✅ | ✅ | PK composta; `data_conclusao` depende do par inteiro |
| tentativa_questionario | ✅ | ✅ | ✅ | |
| pagamento | ✅ | ✅ | ✅ | `valor` é fato histórico da transação, não depende do curso (ver Entrega 1, seção 3) |
| certificado, avaliacao_curso | ✅ | ✅ | ✅ | Não guardam nome do aluno nem do curso, que são obtidos por junção |

**Como a estrutura final evita os problemas da planilha:**

| Anomalia | Antes | Depois |
|---|---|---|
| Atualização | Nome do instrutor repetido em N linhas | Alterado em **uma** linha de `usuario` |
| Inserção | Curso só existia se tivesse aluno | `curso` existe independente de `matricula` |
| Exclusão | Apagar a matrícula apagava o curso | Apagar (cancelar) a matrícula não afeta `curso` |

## 7. Verificação de consistência com a Entrega 1

| Verificação | Resultado |
|---|---|
| Cada entidade do MER virou tabela | ✅ 15 entidades → 15 tabelas |
| Cada atributo do MER está em uma coluna | ✅ Os nomes foram mantidos. A única mudança são as FKs, que não existem no conceitual |
| Cada relacionamento 1:N virou FK no lado N | ✅ R3–R8, R12 |
| Cada 1:1 virou FK com UNIQUE ou PK compartilhada | ✅ R1, R2 (PK = FK); R13, R14 (FK UNIQUE) |
| Cada N:N virou tabela associativa | ✅ R9 `matricula`, R10 `progresso_aula`, R11 `tentativa_questionario` |
| Domínios de valores do MER viraram CHECK | ✅ Todos da Entrega 1, seção 3, mais `aluno.escolaridade` |
| Decisões D-01 a D-08 | ✅ |

**Detalhamentos novos nesta entrega**, que não mudam o MER:

1. `usuario.cpf` é opcional (minimização de dados, LGPD).
2. `aluno.escolaridade` tem lista fechada de valores.
3. Regras de coerência entre colunas: data de conclusão × status (matrícula), data de publicação × status (curso), data de confirmação × status (pagamento).

Essas três decisões serão levadas para o dicionário de dados (Entrega 3) e para os scripts (Entrega 4).
