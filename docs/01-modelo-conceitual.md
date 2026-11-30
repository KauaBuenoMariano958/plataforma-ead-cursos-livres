# Entrega 1 — Modelo Conceitual (MER)

## 1. Funcionamento do sistema

A plataforma reúne três tipos de pessoas: **alunos**, que compram e estudam os cursos; **instrutores**, que criam e mantêm os cursos; e **administradores**, que cuidam do catálogo e publicam os cursos.

Todo curso pertence a uma **categoria** e tem um **instrutor responsável**. O conteúdo é organizado em dois níveis: o curso é dividido em **módulos** e cada módulo é dividido em **aulas**. As aulas podem ter **materiais** de apoio (PDFs, links, arquivos), e um módulo pode ter **questionários** que o aluno precisa fazer para provar que aprendeu.

Quando o aluno entra em um curso, é criada uma **matrícula**. Ela é o centro do modelo, porque tudo o que acontece com "este aluno neste curso" fica ligado a ela:

- os **pagamentos** da compra;
- o **progresso** (quais aulas ele concluiu);
- as **tentativas** nos questionários;
- o **certificado**, emitido quando ele conclui o curso;
- a **avaliação** que ele deixa sobre o curso.

## 2. Entidades

| Entidade | Classificação | Por que existe |
|---|---|---|
| USUARIO | Forte — generalização | Guarda os dados comuns a qualquer pessoa da plataforma (nome, e-mail, CPF, senha). Evita repetir esses dados em várias tabelas. |
| ALUNO | Especialização de USUARIO | Dados que só fazem sentido para quem estuda. |
| INSTRUTOR | Especialização de USUARIO | Dados que só fazem sentido para quem ensina. |
| CATEGORIA | Forte | Organiza o catálogo para busca e relatórios. |
| CURSO | Forte | O produto vendido pela plataforma. |
| MODULO | Fraca (depende de CURSO) | Agrupa aulas dentro de um curso. Não existe módulo sem curso. |
| AULA | Fraca (depende de MODULO) | Unidade de conteúdo e também unidade de medida do progresso. |
| MATERIAL | Fraca (depende de AULA) | Arquivos e links de apoio de uma aula. |
| QUESTIONARIO | Fraca (depende de MODULO) | Atividade avaliativa com nota mínima para aprovação. |
| MATRICULA | **Associativa** (ALUNO × CURSO) | O relacionamento aluno–curso tem atributos próprios (data, status) e participa de outros relacionamentos. Por isso vira entidade. |
| PROGRESSO_AULA | **Associativa** (MATRICULA × AULA) | Registra quando o aluno concluiu cada aula. |
| TENTATIVA_QUESTIONARIO | **Associativa** (MATRICULA × QUESTIONARIO) | Registra cada tentativa e a nota obtida. |
| PAGAMENTO | Fraca (depende de MATRICULA) | Valor, forma e situação do pagamento da matrícula. |
| CERTIFICADO | Fraca (depende de MATRICULA) | Comprovante de conclusão do curso. |
| AVALIACAO_CURSO | Fraca (depende de MATRICULA) | Opinião do aluno sobre o curso (nota e comentário). |

**Sobre a especialização de USUARIO:** ela é **parcial e sobreposta**.

- **Sobreposta:** a mesma pessoa pode ser aluna e instrutora ao mesmo tempo, já que um instrutor também pode comprar cursos de outros instrutores.
- **Parcial:** um usuário pode não ser nenhum dos dois, como um administrador que só gerencia a plataforma.

O administrador **não** virou entidade própria porque não tem atributos exclusivos. Ele é representado pelo atributo `administrador` (sim/não) em USUARIO.

## 3. Atributos principais

> No modelo conceitual registramos os atributos do negócio. Tipos de dados e tamanhos ficam para o modelo lógico (Entrega 2). **Sublinhado = identificador.**

| Entidade | Atributos |
|---|---|
| USUARIO | <u>id_usuario</u>, nome, email, cpf, senha_hash, telefone, administrador, ativo, data_cadastro |
| ALUNO | <u>id_usuario</u> (herdado), data_nascimento, escolaridade |
| INSTRUTOR | <u>id_usuario</u> (herdado), biografia, area_atuacao |
| CATEGORIA | <u>id_categoria</u>, nome, descricao |
| CURSO | <u>id_curso</u>, titulo, descricao, preco, carga_horaria, nivel, status, data_criacao, data_publicacao |
| MODULO | <u>id_modulo</u>, titulo, descricao, ordem |
| AULA | <u>id_aula</u>, titulo, tipo, url_conteudo, duracao_minutos, ordem |
| MATERIAL | <u>id_material</u>, titulo, tipo, url |
| QUESTIONARIO | <u>id_questionario</u>, titulo, nota_minima |
| MATRICULA | <u>id_matricula</u>, data_matricula, status, data_conclusao |
| PROGRESSO_AULA | data_conclusao *(identificada por matrícula + aula)* |
| TENTATIVA_QUESTIONARIO | <u>id_tentativa</u>, nota, data_tentativa |
| PAGAMENTO | <u>id_pagamento</u>, valor, forma_pagamento, status, data_criacao, data_confirmacao |
| CERTIFICADO | <u>id_certificado</u>, codigo_verificacao, data_emissao |
| AVALIACAO_CURSO | <u>id_avaliacao</u>, nota, comentario, data_avaliacao |

**Domínios de valores** (viram `CHECK` no modelo físico):

| Atributo | Valores permitidos |
|---|---|
| CURSO.nivel | INICIANTE, INTERMEDIARIO, AVANCADO |
| CURSO.status | RASCUNHO, PUBLICADO, ARQUIVADO |
| AULA.tipo | VIDEO, TEXTO |
| MATERIAL.tipo | PDF, LINK, ARQUIVO |
| MATRICULA.status | PENDENTE, ATIVA, CONCLUIDA, CANCELADA |
| PAGAMENTO.forma_pagamento | PIX, CARTAO, BOLETO |
| PAGAMENTO.status | PENDENTE, APROVADO, RECUSADO |
| QUESTIONARIO.nota_minima / TENTATIVA.nota | 0 a 10 |
| AVALIACAO_CURSO.nota | 1 a 5 |

### Atributos que decidimos **não** guardar (derivados)

| Informação | Por que não guardamos | Como será obtida |
|---|---|---|
| Percentual de progresso | Mudaria a cada aula concluída e poderia ficar inconsistente | Aulas concluídas ÷ total de aulas do curso (view/function) |
| Média de avaliação do curso | Mudaria a cada nova avaliação | `AVG(nota)` em AVALIACAO_CURSO |
| Quantidade de alunos do curso | Derivada das matrículas | `COUNT` em MATRICULA |
| Nome do aluno e do curso no certificado | Já existem em USUARIO e CURSO | Junção a partir da matrícula |

### Atributo que **parece** redundante, mas não é

`PAGAMENTO.valor` parece repetir `CURSO.preco`, mas são informações diferentes. O preço é o valor **atual** do curso e pode mudar amanhã. O valor do pagamento é o que o aluno **efetivamente pagou** naquele dia. Sem essa coluna, uma mudança de preço alteraria o histórico financeiro da plataforma (RN-07).

## 4. Relacionamentos e cardinalidades

Notação (mínimo, máximo) lida a partir de cada lado.

| # | Relacionamento | Entidades | Cardinalidade | Leitura |
|---|---|---|---|---|
| R1 | é (especialização) | USUARIO — ALUNO | 1:1 | Um usuário pode ser (0,1) aluno; todo aluno é (1,1) um usuário |
| R2 | é (especialização) | USUARIO — INSTRUTOR | 1:1 | Um usuário pode ser (0,1) instrutor; todo instrutor é (1,1) um usuário |
| R3 | ministra | INSTRUTOR — CURSO | 1:N | Um instrutor é responsável por (0,N) cursos; um curso tem (1,1) instrutor |
| R4 | classifica | CATEGORIA — CURSO | 1:N | Uma categoria tem (0,N) cursos; um curso pertence a (1,1) categoria |
| R5 | contém | CURSO — MODULO | 1:N | Um curso tem (0,N) módulos; um módulo pertence a (1,1) curso |
| R6 | contém | MODULO — AULA | 1:N | Um módulo tem (0,N) aulas; uma aula pertence a (1,1) módulo |
| R7 | possui | AULA — MATERIAL | 1:N | Uma aula tem (0,N) materiais; um material pertence a (1,1) aula |
| R8 | avalia com | MODULO — QUESTIONARIO | 1:N | Um módulo tem (0,N) questionários; um questionário pertence a (1,1) módulo |
| R9 | matricula | ALUNO — CURSO (via MATRICULA) | **N:N** | Um aluno faz (0,N) matrículas; um curso recebe (0,N) matrículas |
| R10 | conclui | MATRICULA — AULA (via PROGRESSO_AULA) | **N:N** | Uma matrícula registra (0,N) aulas concluídas; uma aula é concluída em (0,N) matrículas |
| R11 | tenta | MATRICULA — QUESTIONARIO (via TENTATIVA) | **N:N** | Uma matrícula tem (0,N) tentativas; um questionário recebe (0,N) tentativas |
| R12 | paga | MATRICULA — PAGAMENTO | 1:N | Uma matrícula tem (0,N) pagamentos; um pagamento pertence a (1,1) matrícula |
| R13 | gera | MATRICULA — CERTIFICADO | 1:1 | Uma matrícula gera (0,1) certificado; um certificado pertence a (1,1) matrícula |
| R14 | recebe | MATRICULA — AVALIACAO_CURSO | 1:1 | Uma matrícula tem (0,1) avaliação; uma avaliação pertence a (1,1) matrícula |

### Regras dos relacionamentos

- **R3 — um único instrutor por curso** (decisão D-08). Coautoria ficaria em uma tabela associativa, mas isso não foi pedido e complicaria o modelo sem ganho real.
- **R5/R6 — mínimo 0.** O curso pode existir sem módulos enquanto está em RASCUNHO, porque o instrutor monta o conteúdo aos poucos. Para **publicar**, o curso precisa ter pelo menos uma aula. Essa regra é de processo e será tratada na Entrega 5.
- **R9 — por que N:N vira a entidade MATRICULA.** Um aluno pode cursar vários cursos e um curso tem vários alunos. Além disso, o vínculo tem atributos próprios (data, status, conclusão) e se relaciona com pagamento, progresso, certificado e avaliação. Por isso ele é uma entidade associativa, e não apenas uma ligação.
- **R9 — rematrícula** (decisão D-06). O mesmo aluno pode ter mais de uma matrícula no mesmo curso **ao longo do tempo** (por exemplo, cancelou e voltou), mas nunca duas não canceladas ao mesmo tempo (RN-04). Por isso MATRICULA tem identificador próprio, em vez de usar o par aluno+curso como chave.
- **R10 — o progresso aponta para a matrícula, não para o aluno.** Se o aluno cancelar e se matricular de novo, o progresso de cada matrícula fica separado. Também evita repetir aluno e curso em cada registro de progresso.
- **R10 — identificação.** Só existe registro quando a aula é concluída. Por isso a própria dupla (matrícula, aula) identifica o progresso e não é preciso um id extra.
- **R11 — várias tentativas.** O aluno pode refazer o questionário quantas vezes quiser. Para o certificado vale a **maior nota** (RN-10). Como a mesma dupla matrícula+questionário se repete, a tentativa precisa de identificador próprio.
- **R12 — 1:N e não 1:1.** Um pagamento recusado no cartão seguido de um PIX aprovado gera dois registros. Assim guardamos o histórico real.
- **R13/R14 — ligados à matrícula.** Certificado e avaliação só fazem sentido para "este aluno neste curso", que é exatamente o que a matrícula representa. Ligar ao aluno e ao curso separadamente criaria duas FKs redundantes, com risco de apontarem para combinações que não existem.

## 5. Diagrama

### 5.1 Notação Peter Chen (entidades, relacionamentos e cardinalidades)

Fonte editável: [`diagramas/mer-conceitual-chen.mmd`](../diagramas/mer-conceitual-chen.mmd). Para entregar no **brModelo**, basta reproduzir este diagrama: retângulos são entidades, losangos são relacionamentos e os rótulos das linhas são as cardinalidades. Os atributos estão na seção 3.

```mermaid
flowchart LR
    USUARIO[USUARIO]
    ALUNO[ALUNO]
    INSTRUTOR[INSTRUTOR]
    CATEGORIA[CATEGORIA]
    CURSO[CURSO]
    MODULO[MODULO]
    AULA[AULA]
    MATERIAL[MATERIAL]
    QUESTIONARIO[QUESTIONARIO]
    MATRICULA[[MATRICULA]]
    PAGAMENTO[PAGAMENTO]
    CERTIFICADO[CERTIFICADO]
    AVALIACAO[AVALIACAO_CURSO]

    ESP{{"especialização<br/>parcial / sobreposta"}}
    USUARIO --- ESP
    ESP --- ALUNO
    ESP --- INSTRUTOR

    R3{ministra}
    INSTRUTOR ---|"(1,1)"| R3 ---|"(0,N)"| CURSO
    R4{classifica}
    CATEGORIA ---|"(1,1)"| R4 ---|"(0,N)"| CURSO
    R5{contém}
    CURSO ---|"(1,1)"| R5 ---|"(0,N)"| MODULO
    R6{contém}
    MODULO ---|"(1,1)"| R6 ---|"(0,N)"| AULA
    R7{possui}
    AULA ---|"(1,1)"| R7 ---|"(0,N)"| MATERIAL
    R8{avalia com}
    MODULO ---|"(1,1)"| R8 ---|"(0,N)"| QUESTIONARIO

    R9{matricula}
    ALUNO ---|"(0,N)"| R9 ---|"(0,N)"| CURSO
    R9 -.- MATRICULA

    R10{conclui}
    MATRICULA ---|"(0,N)"| R10 ---|"(0,N)"| AULA
    R11{tenta}
    MATRICULA ---|"(0,N)"| R11 ---|"(0,N)"| QUESTIONARIO
    R12{paga}
    MATRICULA ---|"(1,1)"| R12 ---|"(0,N)"| PAGAMENTO
    R13{gera}
    MATRICULA ---|"(1,1)"| R13 ---|"(0,1)"| CERTIFICADO
    R14{recebe}
    MATRICULA ---|"(1,1)"| R14 ---|"(0,1)"| AVALIACAO
```

> MATRICULA aparece com borda dupla por ser a **entidade associativa** que nasce do relacionamento N:N *matricula*. PROGRESSO_AULA e TENTATIVA_QUESTIONARIO são os relacionamentos N:N *conclui* e *tenta*, que têm atributos (data, nota) e por isso também viram tabelas no modelo lógico.

### 5.2 Visão com atributos (pé-de-galinha)

Fonte editável: [`diagramas/mer-conceitual.mmd`](../diagramas/mer-conceitual.mmd).

```mermaid
erDiagram
    USUARIO ||--o| ALUNO : "é"
    USUARIO ||--o| INSTRUTOR : "é"
    INSTRUTOR ||--o{ CURSO : "ministra"
    CATEGORIA ||--o{ CURSO : "classifica"
    CURSO ||--o{ MODULO : "contém"
    MODULO ||--o{ AULA : "contém"
    AULA ||--o{ MATERIAL : "possui"
    MODULO ||--o{ QUESTIONARIO : "avalia com"
    ALUNO ||--o{ MATRICULA : "faz"
    CURSO ||--o{ MATRICULA : "recebe"
    MATRICULA ||--o{ PROGRESSO_AULA : "registra"
    AULA ||--o{ PROGRESSO_AULA : "é concluída em"
    MATRICULA ||--o{ TENTATIVA_QUESTIONARIO : "tem"
    QUESTIONARIO ||--o{ TENTATIVA_QUESTIONARIO : "recebe"
    MATRICULA ||--o{ PAGAMENTO : "paga"
    MATRICULA ||--o| CERTIFICADO : "gera"
    MATRICULA ||--o| AVALIACAO_CURSO : "recebe"

    USUARIO {
        id id_usuario
        texto nome
        texto email
        texto cpf
        texto senha_hash
        texto telefone
        booleano administrador
        booleano ativo
        datahora data_cadastro
    }
    ALUNO {
        id id_usuario
        data data_nascimento
        texto escolaridade
    }
    INSTRUTOR {
        id id_usuario
        texto biografia
        texto area_atuacao
    }
    CATEGORIA {
        id id_categoria
        texto nome
        texto descricao
    }
    CURSO {
        id id_curso
        texto titulo
        texto descricao
        dinheiro preco
        inteiro carga_horaria
        texto nivel
        texto status
        datahora data_criacao
        datahora data_publicacao
    }
    MODULO {
        id id_modulo
        texto titulo
        texto descricao
        inteiro ordem
    }
    AULA {
        id id_aula
        texto titulo
        texto tipo
        texto url_conteudo
        inteiro duracao_minutos
        inteiro ordem
    }
    MATERIAL {
        id id_material
        texto titulo
        texto tipo
        texto url
    }
    QUESTIONARIO {
        id id_questionario
        texto titulo
        decimal nota_minima
    }
    MATRICULA {
        id id_matricula
        datahora data_matricula
        texto status
        datahora data_conclusao
    }
    PROGRESSO_AULA {
        datahora data_conclusao
    }
    TENTATIVA_QUESTIONARIO {
        id id_tentativa
        decimal nota
        datahora data_tentativa
    }
    PAGAMENTO {
        id id_pagamento
        dinheiro valor
        texto forma_pagamento
        texto status
        datahora data_criacao
        datahora data_confirmacao
    }
    CERTIFICADO {
        id id_certificado
        texto codigo_verificacao
        datahora data_emissao
    }
    AVALIACAO_CURSO {
        id id_avaliacao
        inteiro nota
        texto comentario
        datahora data_avaliacao
    }
```

## 6. Decisões de modelagem

1. **Generalização de USUARIO, em vez de tabelas ALUNO e INSTRUTOR independentes.** Login, e-mail e CPF ficam em um só lugar. Assim o e-mail é único na plataforma inteira e uma pessoa pode ser aluna e instrutora com uma única conta.
2. **ALUNO guarda a data de nascimento.** Não é um dado decorativo. A LGPD (art. 14) exige tratamento especial para dados de menores de idade, e a plataforma precisa saber se o aluno é menor.
3. **CURSO.carga_horaria é informada, não calculada.** A carga horária do certificado inclui estudo, exercícios e leitura de materiais, não só a soma da duração dos vídeos. Por isso não é um dado derivado.
4. **MATRICULA é o centro do modelo.** Pagamento, progresso, tentativas, certificado e avaliação apontam para ela. Isso elimina redundância e garante que cada registro pertence a um vínculo aluno–curso que realmente existe.
5. **Questionário guarda só a nota mínima, e a tentativa guarda só a nota.** O banco de questões ficou fora do escopo (seção 3 do doc 00). Isso mantém o modelo enxuto, sem perder a regra de aprovação.
6. **Exclusão lógica.** Cursos são **arquivados** (status) e usuários são **desativados** (`ativo`), nunca apagados. Apagar um curso com alunos destruiria matrículas, pagamentos e certificados já emitidos.
7. **Nada de atributos derivados.** Progresso, médias e contagens são calculados (seção 3), o que evita dados inconsistentes.

## 7. Verificação de consistência

| Verificação | Resultado |
|---|---|
| Toda entidade identificada na análise inicial está no MER | ✅ 15 entidades |
| Todo RF tem entidade que o suporta | ✅ RF-01 USUARIO/ALUNO/INSTRUTOR · RF-02 CATEGORIA · RF-03/06 CURSO · RF-04 MODULO/AULA · RF-05 MATERIAL · RF-07 MATRICULA · RF-08 PAGAMENTO · RF-09/10 PROGRESSO_AULA · RF-11 QUESTIONARIO · RF-12 TENTATIVA · RF-13/14 CERTIFICADO · RF-15 AVALIACAO_CURSO · RF-16 consultas sobre MATRICULA/PAGAMENTO/AVALIACAO |
| Todo N:N tem entidade associativa | ✅ R9 MATRICULA, R10 PROGRESSO_AULA, R11 TENTATIVA_QUESTIONARIO |
| Os dois diagramas mostram os mesmos relacionamentos | ✅ 14 relacionamentos nos dois |
| Nenhum atributo derivado armazenado | ✅ (exceção justificada: PAGAMENTO.valor) |
| Decisões D-01 a D-08 respeitadas | ✅ |
