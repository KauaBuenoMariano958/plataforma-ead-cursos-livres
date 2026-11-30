# Entrega 3 — Dicionário de Dados e Glossário

O dicionário documenta **cada coluna de cada tabela** do modelo lógico (Entrega 2): o significado da coluna, o tipo, as restrições e o valor padrão. Ele é a referência que o grupo usou para escrever os scripts da Entrega 4. Os nomes das constraints definidos aqui são exatamente os que aparecem no SQL.

## 1. Padrões de nomenclatura

### 1.1 Tabelas e colunas

| Elemento | Padrão | Exemplo |
|---|---|---|
| Tabela | minúsculo, singular, `snake_case`, sem acento | `avaliacao_curso` |
| Coluna | minúsculo, `snake_case`, sem acento | `data_conclusao` |
| Chave primária | `id_<tabela>` | `id_matricula` |
| Chave estrangeira | Nome da PK referenciada, ou nome do papel quando aponta para especialização | `id_curso`, `id_aluno` |
| Datas | Prefixo `data_` | `data_emissao` |
| Booleanos | Adjetivo ou substantivo que responde "sim/não" | `ativo`, `administrador` |

### 1.2 Constraints e índices

| Tipo | Padrão | Exemplo |
|---|---|---|
| Chave primária | `pk_<tabela>` | `pk_curso` |
| Chave estrangeira | `fk_<tabela>_<referenciada>` | `fk_curso_categoria` |
| Unicidade | `uq_<tabela>_<coluna(s)>` | `uq_usuario_email` |
| Verificação | `ck_<tabela>_<regra>` | `ck_matricula_status` |
| Índice comum | `ix_<tabela>_<coluna(s)>` | `ix_curso_status` |
| Índice único (parcial) | `ux_<tabela>_<descrição>` | `ux_matricula_aluno_curso_ativa` |

Nomear as constraints facilita o diagnóstico de erros. Se um INSERT falhar, a mensagem do PostgreSQL diz, por exemplo, `violates check constraint "ck_matricula_status"`, e qualquer pessoa do grupo sabe na hora qual regra foi violada.

### 1.3 Legenda das tabelas

**PK** chave primária · **FK** chave estrangeira · **NN** NOT NULL (obrigatório) · **UQ** UNIQUE (único) · "—" não se aplica.

---

## 2. Dicionário por tabela

### 2.1 `usuario`

Cadastro de qualquer pessoa que acessa a plataforma (aluno, instrutor ou administrador). Guarda os dados de identificação e login.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do usuário | id_usuario | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Nome completo | nome | VARCHAR | 100 | — | Sim | Não | — | Nome que aparece no perfil e no certificado |
| E-mail | email | VARCHAR | 150 | — | Sim | Sim | — | Login de acesso e canal de contato |
| CPF | cpf | CHAR | 11 | — | Não | Sim | — | Somente dígitos. Opcional (minimização LGPD) |
| Hash da senha | senha_hash | VARCHAR | 100 | — | Sim | Não | — | Resultado bcrypt da senha. A senha em texto nunca é guardada |
| Telefone | telefone | VARCHAR | 20 | — | Não | Não | — | Telefone de contato, com DDD |
| É administrador | administrador | BOOLEAN | — | — | Sim | Não | FALSE | Indica se o usuário administra a plataforma |
| Ativo | ativo | BOOLEAN | — | — | Sim | Não | TRUE | FALSE = conta desativada (exclusão lógica) |
| Data de cadastro | data_cadastro | TIMESTAMPTZ | — | — | Sim | Não | now() | Momento em que a conta foi criada |

**Constraints:** `pk_usuario` · `uq_usuario_email` · `uq_usuario_cpf` · `ck_usuario_cpf_digitos` (cpf com exatamente 11 dígitos numéricos).

### 2.2 `aluno`

Especialização de `usuario` com os dados de quem estuda na plataforma.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do usuário | id_usuario | INTEGER | — | PK, FK | Sim | Sim | — | Mesmo código do usuário (relação 1:1) |
| Data de nascimento | data_nascimento | DATE | — | — | Sim | Não | — | Usada para identificar menores de idade (LGPD, art. 14) |
| Escolaridade | escolaridade | VARCHAR | 20 | — | Não | Não | — | FUNDAMENTAL, MEDIO, SUPERIOR ou POS_GRADUACAO |

**Constraints:** `pk_aluno` · `fk_aluno_usuario` → usuario (ON DELETE RESTRICT) · `ck_aluno_data_nascimento` (não pode ser futura) · `ck_aluno_escolaridade`.

### 2.3 `instrutor`

Especialização de `usuario` com os dados de quem cria e ministra cursos.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do usuário | id_usuario | INTEGER | — | PK, FK | Sim | Sim | — | Mesmo código do usuário (relação 1:1) |
| Área de atuação | area_atuacao | VARCHAR | 100 | — | Sim | Não | — | Especialidade principal do instrutor |
| Biografia | biografia | TEXT | — | — | Não | Não | — | Apresentação exibida na página do curso |

**Constraints:** `pk_instrutor` · `fk_instrutor_usuario` → usuario (ON DELETE RESTRICT).

### 2.4 `categoria`

Classificação dos cursos no catálogo.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código da categoria | id_categoria | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Nome | nome | VARCHAR | 60 | — | Sim | Sim | — | Nome exibido no catálogo |
| Descrição | descricao | VARCHAR | 255 | — | Não | Não | — | Explicação do que a categoria abrange |

**Constraints:** `pk_categoria` · `uq_categoria_nome`.

### 2.5 `curso`

Produto vendido pela plataforma.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do curso | id_curso | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Instrutor responsável | id_instrutor | INTEGER | — | FK | Sim | Não | — | Instrutor autor do curso |
| Categoria | id_categoria | INTEGER | — | FK | Sim | Não | — | Categoria do catálogo |
| Título | titulo | VARCHAR | 150 | — | Sim | Não | — | Nome do curso |
| Descrição | descricao | TEXT | — | — | Sim | Não | — | Apresentação, objetivos e público-alvo |
| Preço | preco | NUMERIC | 10,2 | — | Sim | Não | 0 | Preço atual em reais. 0 = curso gratuito |
| Carga horária | carga_horaria | SMALLINT | — | — | Sim | Não | — | Horas informadas no certificado |
| Nível | nivel | VARCHAR | 13 | — | Sim | Não | — | INICIANTE, INTERMEDIARIO ou AVANCADO |
| Status | status | VARCHAR | 9 | — | Sim | Não | 'RASCUNHO' | RASCUNHO, PUBLICADO ou ARQUIVADO |
| Data de criação | data_criacao | TIMESTAMPTZ | — | — | Sim | Não | now() | Quando o curso foi cadastrado |
| Data de publicação | data_publicacao | TIMESTAMPTZ | — | — | Não* | Não | — | Quando o curso foi publicado. *Obrigatória se status = PUBLICADO |

**Constraints:** `pk_curso` · `fk_curso_instrutor` → instrutor(id_usuario) (RESTRICT) · `fk_curso_categoria` → categoria (RESTRICT) · `ck_curso_preco` (≥ 0) · `ck_curso_carga_horaria` (> 0) · `ck_curso_nivel` · `ck_curso_status` · `ck_curso_publicacao` (status PUBLICADO exige data_publicacao).

### 2.6 `modulo`

Divisão do conteúdo de um curso.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do módulo | id_modulo | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Curso | id_curso | INTEGER | — | FK | Sim | Não* | — | Curso ao qual o módulo pertence |
| Título | titulo | VARCHAR | 150 | — | Sim | Não | — | Nome do módulo |
| Descrição | descricao | VARCHAR | 500 | — | Não | Não | — | Resumo do conteúdo do módulo |
| Ordem | ordem | SMALLINT | — | — | Sim | Não* | — | Posição do módulo no curso (1, 2, 3…) |

\* `id_curso` + `ordem` formam uma combinação única.

**Constraints:** `pk_modulo` · `fk_modulo_curso` → curso (**CASCADE**) · `ck_modulo_ordem` (> 0) · `uq_modulo_curso_ordem`.

### 2.7 `aula`

Unidade de conteúdo. É também a unidade usada para medir o progresso do aluno.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código da aula | id_aula | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Módulo | id_modulo | INTEGER | — | FK | Sim | Não* | — | Módulo ao qual a aula pertence |
| Título | titulo | VARCHAR | 150 | — | Sim | Não | — | Nome da aula |
| Tipo | tipo | VARCHAR | 5 | — | Sim | Não | — | VIDEO ou TEXTO |
| URL do conteúdo | url_conteudo | VARCHAR | 500 | — | Sim | Não | — | Endereço do vídeo ou da página de texto |
| Duração (min) | duracao_minutos | SMALLINT | — | — | Sim | Não | — | Tempo estimado da aula, em minutos |
| Ordem | ordem | SMALLINT | — | — | Sim | Não* | — | Posição da aula no módulo |

\* `id_modulo` + `ordem` formam uma combinação única.

**Constraints:** `pk_aula` · `fk_aula_modulo` → modulo (**CASCADE**) · `ck_aula_tipo` · `ck_aula_duracao` (> 0) · `ck_aula_ordem` (> 0) · `uq_aula_modulo_ordem`.

### 2.8 `material`

Arquivos e links de apoio de uma aula.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do material | id_material | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Aula | id_aula | INTEGER | — | FK | Sim | Não | — | Aula à qual o material pertence |
| Título | titulo | VARCHAR | 150 | — | Sim | Não | — | Nome exibido para download/acesso |
| Tipo | tipo | VARCHAR | 7 | — | Sim | Não | — | PDF, LINK ou ARQUIVO |
| URL | url | VARCHAR | 500 | — | Sim | Não | — | Endereço do arquivo ou do link |

**Constraints:** `pk_material` · `fk_material_aula` → aula (**CASCADE**) · `ck_material_tipo`.

### 2.9 `questionario`

Atividade avaliativa de um módulo.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do questionário | id_questionario | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Módulo | id_modulo | INTEGER | — | FK | Sim | Não | — | Módulo avaliado |
| Título | titulo | VARCHAR | 150 | — | Sim | Não | — | Nome do questionário |
| Nota mínima | nota_minima | NUMERIC | 4,2 | — | Sim | Não | 6.00 | Nota necessária para aprovação (0 a 10) |

**Constraints:** `pk_questionario` · `fk_questionario_modulo` → modulo (**CASCADE**) · `ck_questionario_nota_minima` (0 a 10).

### 2.10 `matricula`

Vínculo entre um aluno e um curso. É o centro do modelo.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código da matrícula | id_matricula | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Aluno | id_aluno | INTEGER | — | FK | Sim | Não* | — | Aluno matriculado |
| Curso | id_curso | INTEGER | — | FK | Sim | Não* | — | Curso da matrícula |
| Data da matrícula | data_matricula | TIMESTAMPTZ | — | — | Sim | Não | now() | Quando a matrícula foi feita |
| Status | status | VARCHAR | 9 | — | Sim | Não | 'PENDENTE' | PENDENTE, ATIVA, CONCLUIDA ou CANCELADA |
| Data de conclusão | data_conclusao | TIMESTAMPTZ | — | — | Não** | Não | — | Quando o aluno concluiu o curso |

\* Único entre as matrículas **não canceladas** (índice único parcial).
\** Preenchida se e somente se status = CONCLUIDA.

**Constraints:** `pk_matricula` · `fk_matricula_aluno` → aluno(id_usuario) (RESTRICT) · `fk_matricula_curso` → curso (RESTRICT) · `ck_matricula_status` · `ck_matricula_conclusao` · índice `ux_matricula_aluno_curso_ativa` (UNIQUE em id_aluno, id_curso WHERE status ≠ 'CANCELADA').

### 2.11 `progresso_aula`

Registro de cada aula concluída dentro de uma matrícula. Só existe linha quando a aula foi concluída.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Matrícula | id_matricula | INTEGER | — | PK, FK | Sim | Sim* | — | Matrícula do aluno |
| Aula | id_aula | INTEGER | — | PK, FK | Sim | Sim* | — | Aula concluída |
| Data de conclusão | data_conclusao | TIMESTAMPTZ | — | — | Sim | Não | now() | Quando o aluno concluiu a aula |

\* A combinação (id_matricula, id_aula) é a PK, portanto única.

**Constraints:** `pk_progresso_aula` · `fk_progresso_aula_matricula` → matricula (RESTRICT) · `fk_progresso_aula_aula` → aula (RESTRICT).

### 2.12 `tentativa_questionario`

Cada vez que o aluno responde um questionário.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código da tentativa | id_tentativa | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Matrícula | id_matricula | INTEGER | — | FK | Sim | Não | — | Matrícula do aluno que respondeu |
| Questionário | id_questionario | INTEGER | — | FK | Sim | Não | — | Questionário respondido |
| Nota | nota | NUMERIC | 4,2 | — | Sim | Não | — | Nota obtida (0 a 10), calculada pela aplicação |
| Data da tentativa | data_tentativa | TIMESTAMPTZ | — | — | Sim | Não | now() | Quando a tentativa foi registrada |

**Constraints:** `pk_tentativa_questionario` · `fk_tentativa_matricula` → matricula (RESTRICT) · `fk_tentativa_questionario` → questionario (RESTRICT) · `ck_tentativa_nota` (0 a 10).

### 2.13 `pagamento`

Transação de pagamento de uma matrícula.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do pagamento | id_pagamento | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Matrícula | id_matricula | INTEGER | — | FK | Sim | Não | — | Matrícula que está sendo paga |
| Valor | valor | NUMERIC | 10,2 | — | Sim | Não | — | Valor cobrado, registrado no momento da compra |
| Forma de pagamento | forma_pagamento | VARCHAR | 6 | — | Sim | Não | — | PIX, CARTAO ou BOLETO |
| Status | status | VARCHAR | 8 | — | Sim | Não | 'PENDENTE' | PENDENTE, APROVADO ou RECUSADO |
| Data de criação | data_criacao | TIMESTAMPTZ | — | — | Sim | Não | now() | Quando a cobrança foi gerada |
| Data de confirmação | data_confirmacao | TIMESTAMPTZ | — | — | Não* | Não | — | Quando o pagamento foi aprovado. *Obrigatória se APROVADO |

**Constraints:** `pk_pagamento` · `fk_pagamento_matricula` → matricula (RESTRICT) · `ck_pagamento_valor` (> 0) · `ck_pagamento_forma` · `ck_pagamento_status` · `ck_pagamento_confirmacao`.

### 2.14 `certificado`

Comprovante de conclusão de um curso.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código do certificado | id_certificado | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Matrícula | id_matricula | INTEGER | — | FK | Sim | Sim | — | Matrícula concluída (no máximo um certificado por matrícula) |
| Código de verificação | codigo_verificacao | UUID | — | — | Sim | Sim | gen_random_uuid() | Código público para validar a autenticidade |
| Data de emissão | data_emissao | TIMESTAMPTZ | — | — | Sim | Não | now() | Quando o certificado foi emitido |

**Constraints:** `pk_certificado` · `fk_certificado_matricula` → matricula (RESTRICT) · `uq_certificado_matricula` · `uq_certificado_codigo`.

### 2.15 `avaliacao_curso`

Opinião do aluno sobre o curso.

| Nome lógico | Nome físico | Tipo | Tamanho | PK/FK | NN | UQ | DEFAULT | Descrição |
|---|---|---|---|---|---|---|---|---|
| Código da avaliação | id_avaliacao | INTEGER | — | PK | Sim | Sim | IDENTITY | Identificador gerado automaticamente |
| Matrícula | id_matricula | INTEGER | — | FK | Sim | Sim | — | Matrícula de quem avaliou (uma avaliação por matrícula) |
| Nota | nota | SMALLINT | — | — | Sim | Não | — | De 1 (ruim) a 5 (excelente) |
| Comentário | comentario | VARCHAR | 1000 | — | Não | Não | — | Texto livre do aluno |
| Data da avaliação | data_avaliacao | TIMESTAMPTZ | — | — | Sim | Não | now() | Quando a avaliação foi feita |

**Constraints:** `pk_avaliacao_curso` · `fk_avaliacao_curso_matricula` → matricula (RESTRICT) · `uq_avaliacao_curso_matricula` · `ck_avaliacao_curso_nota` (1 a 5).

---

## 3. Domínios de valores

Todas as colunas com lista fechada de valores, e o que cada valor significa.

| Tabela.coluna | Valor | Significado |
|---|---|---|
| curso.status | RASCUNHO | Em montagem pelo instrutor; não aparece no catálogo |
| | PUBLICADO | Visível no catálogo e aberto a matrículas |
| | ARQUIVADO | Fora do catálogo; não aceita novas matrículas, mas quem já está matriculado continua com acesso |
| curso.nivel | INICIANTE / INTERMEDIARIO / AVANCADO | Conhecimento prévio esperado do aluno |
| aula.tipo | VIDEO / TEXTO | Formato principal da aula |
| material.tipo | PDF / LINK / ARQUIVO | Documento, link externo ou outro arquivo para download |
| aluno.escolaridade | FUNDAMENTAL / MEDIO / SUPERIOR / POS_GRADUACAO | Maior nível de escolaridade informado |
| matricula.status | PENDENTE | Criada, aguardando pagamento aprovado |
| | ATIVA | Aluno com acesso ao conteúdo |
| | CONCLUIDA | Critérios de conclusão atendidos; certificado pode ser emitido |
| | CANCELADA | Encerrada sem conclusão; o histórico é mantido |
| pagamento.forma_pagamento | PIX / CARTAO / BOLETO | Meio de pagamento escolhido |
| pagamento.status | PENDENTE | Cobrança gerada, aguardando confirmação |
| | APROVADO | Pagamento confirmado; libera a matrícula |
| | RECUSADO | Pagamento negado; o aluno pode tentar novamente |

**Ciclo de vida da matrícula:**

```
            pagamento aprovado
PENDENTE ───────────────────────► ATIVA ──── critérios atendidos ───► CONCLUIDA
   │       (curso gratuito já       │
   │        nasce ATIVA)            │
   └──────────► CANCELADA ◄─────────┘
```

---

## 4. Glossário de termos de negócio

| Termo | Definição na plataforma |
|---|---|
| **Usuário** | Qualquer pessoa com conta na plataforma. Pode ser aluno, instrutor e administrador ao mesmo tempo |
| **Aluno** | Usuário que se matricula em cursos para estudar |
| **Instrutor** | Usuário que cria cursos e é responsável pelo conteúdo deles |
| **Administrador** | Usuário que gerencia o catálogo: categorias, publicação de cursos e suporte |
| **Curso livre** | Curso de curta ou média duração, sem regulamentação do MEC, que dá direito a um certificado de conclusão (não é diploma) |
| **Curso gratuito** | Curso com preço igual a zero; a matrícula fica ativa sem pagamento |
| **Categoria** | Área temática usada para organizar o catálogo (ex.: Programação, Banco de Dados) |
| **Catálogo** | Conjunto de cursos com status PUBLICADO |
| **Publicação** | Ato do administrador de tornar um curso visível e aberto a matrículas |
| **Arquivamento** | Retirar um curso do catálogo sem apagá-lo, preservando matrículas e certificados |
| **Módulo** | Parte de um curso que agrupa aulas sobre um mesmo assunto |
| **Aula** | Menor unidade de conteúdo (vídeo ou texto). É a unidade de medida do progresso |
| **Material didático** | Arquivo ou link complementar a uma aula |
| **Questionário** | Atividade avaliativa de um módulo, com nota de 0 a 10. Não confundir com avaliação do curso |
| **Nota mínima** | Nota que o aluno precisa atingir no questionário para ser aprovado |
| **Tentativa** | Cada vez que o aluno responde um questionário. Para fins de conclusão, vale a maior nota |
| **Matrícula** | Vínculo de um aluno com um curso. Concentra pagamento, progresso, notas, certificado e avaliação |
| **Rematrícula** | Nova matrícula de um aluno em um curso que ele havia cancelado. A matrícula antiga é preservada |
| **Pagamento** | Registro de uma cobrança da matrícula (PIX, cartão ou boleto) e de seu resultado |
| **Valor pago** | Valor cobrado no momento da compra. Pode ser diferente do preço atual do curso |
| **Progresso** | Conjunto de aulas que o aluno concluiu em uma matrícula |
| **Percentual de progresso** | Aulas concluídas ÷ total de aulas do curso × 100. É calculado, nunca armazenado |
| **Conclusão do curso** | Situação em que o aluno concluiu 100% das aulas e atingiu a nota mínima em todos os questionários |
| **Certificado** | Documento que comprova a conclusão do curso, com nome do aluno, curso, carga horária e data |
| **Código de verificação** | Código único (UUID) impresso no certificado, que permite a qualquer pessoa conferir se ele é autêntico |
| **Carga horária** | Horas de estudo atribuídas ao curso pelo instrutor e impressas no certificado |
| **Avaliação do curso** | Nota de 1 a 5 e comentário que o aluno dá ao curso. Não confundir com questionário |
| **Exclusão lógica** | Marcar um registro como inativo (ou arquivado) em vez de apagá-lo do banco |
| **Anonimização** | Substituir os dados pessoais de um usuário por valores genéricos, mantendo o histórico sem identificar a pessoa (LGPD) |

---

## 5. Verificação de consistência com a Entrega 2

| Verificação | Resultado |
|---|---|
| Todas as tabelas do modelo lógico estão documentadas | ✅ 15 de 15 |
| Todas as colunas do modelo lógico estão no dicionário, com o mesmo nome, tipo e tamanho | ✅ 80 colunas |
| NOT NULL, UNIQUE e DEFAULT batem com a seção 3 da Entrega 2 | ✅ |
| Ações ON DELETE batem com a seção 4 da Entrega 2 | ✅ |
| Todo domínio de valores tem significado documentado | ✅ 8 domínios |
| Todo termo de negócio usado nos documentos está no glossário | ✅ |
| Nomes das constraints definidos para uso na Entrega 4 | ✅ |
