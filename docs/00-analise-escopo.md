# 00 — Análise do Cenário e Escopo

**Projeto:** Plataforma EaD — Cursos Livres
**Disciplina:** Banco de Dados — Prof. Wagner
**Grupo CaroninhaGold:** Kauã Bueno Mariano, Murillo Catto, Murilo Ferreira
**SGBD:** PostgreSQL 16

---

## 1. Interpretação do cenário

Uma plataforma de cursos livres funciona como um **marketplace de conteúdo educacional**: instrutores publicam cursos, alunos compram (ou acessam gratuitamente) e estudam no próprio ritmo. Não é um sistema acadêmico de instituição de ensino — não existem turmas, semestres, grade curricular, histórico escolar ou diploma reconhecido pelo MEC.

| Sistema acadêmico (fora do foco) | Cursos Livres (nosso foco) |
|---|---|
| Turmas, semestres, grade curricular | Aluno compra um curso e estuda no próprio ritmo |
| Diploma reconhecido pelo MEC | Certificado de conclusão |
| Professor ligado a disciplina/turma | Instrutor é o autor e responsável pelo curso |
| Frequência e calendário letivo | Progresso individual por aula |
| Mensalidade institucional | Compra avulsa de cada curso (ou gratuito) |

O banco de dados precisa responder a quatro perguntas:

1. **O que é vendido?** — catálogo de cursos, módulos e aulas.
2. **Quem comprou o quê?** — matrículas e pagamentos.
3. **Até onde o aluno chegou?** — progresso por aula e notas nos questionários.
4. **O aluno concluiu?** — certificado e avaliação do curso.

## 2. Funcionamento da plataforma

```
Instrutor cria CURSO (em uma CATEGORIA) → organiza em MÓDULOS → cada módulo tem AULAS → aulas têm MATERIAIS
                                                    └→ módulos podem ter QUESTIONÁRIOS (com nota mínima)
Administrador publica o curso
Aluno se matricula → PAGAMENTO (se o curso não for gratuito) → matrícula ATIVA
Aluno conclui aulas → PROGRESSO registrado por aula
Aluno faz questionários → TENTATIVAS com nota
100% das aulas + nota mínima em todos os questionários → matrícula CONCLUÍDA → CERTIFICADO
Aluno pode avaliar o curso (nota 1–5 + comentário)
```

## 3. Escopo

**Dentro do escopo**

- Usuários (aluno, instrutor, administrador) com login.
- Catálogo: categorias, cursos, módulos, aulas e materiais.
- Matrícula com ciclo de status.
- Registro de pagamento da matrícula (sem integração com gateway).
- Progresso por aula e percentual de conclusão (calculado).
- Questionários por módulo, com nota mínima e tentativas.
- Certificado com código de verificação.
- Avaliação do curso pelo aluno.

**Fora do escopo (limites do sistema)**

- Integração real com gateway de pagamento, nota fiscal, reembolso.
- Banco de questões e alternativas — o banco guarda só a **nota** de cada tentativa; a correção é feita pela aplicação.
- Assinaturas, cupons, carrinho com vários cursos.
- Fórum, chat, lives, notificações.
- Armazenamento de vídeos e arquivos — o banco guarda apenas a URL.
- Repasse financeiro ao instrutor.

## 4. Requisitos funcionais

| ID | Requisito | Prioridade |
|---|---|---|
| RF-01 | Cadastrar usuários; um usuário pode ser aluno, instrutor e/ou administrador | Must |
| RF-02 | Cadastrar categorias de cursos | Must |
| RF-03 | Cadastrar cursos com instrutor responsável, categoria, preço, carga horária e nível | Must |
| RF-04 | Organizar curso em módulos ordenados e módulos em aulas ordenadas | Must |
| RF-05 | Vincular materiais didáticos às aulas | Should |
| RF-06 | Controlar o status de publicação do curso (rascunho, publicado, arquivado) | Must |
| RF-07 | Matricular aluno em curso | Must |
| RF-08 | Registrar pagamento da matrícula e seu status | Must |
| RF-09 | Registrar a conclusão de cada aula pelo aluno | Must |
| RF-10 | Consultar o percentual de progresso do aluno no curso | Must |
| RF-11 | Cadastrar questionários por módulo com nota mínima | Should |
| RF-12 | Registrar tentativas do aluno nos questionários, com nota | Should |
| RF-13 | Emitir certificado quando os critérios de conclusão forem atendidos | Must |
| RF-14 | Validar certificado pelo código de verificação | Should |
| RF-15 | Aluno avaliar o curso (nota 1–5 e comentário) | Should |
| RF-16 | Relatórios: cursos mais vendidos, média de avaliações, faturamento por período | Could |

## 5. Requisitos não funcionais

| ID | Requisito |
|---|---|
| RNF-01 | SGBD PostgreSQL 16; apenas sintaxe PostgreSQL nos scripts |
| RNF-02 | Scripts executáveis em ordem numerada em um banco vazio, sem erros |
| RNF-03 | Nomes em `snake_case`, tabelas no singular, PK `id_<tabela>`, FK com o mesmo nome da PK referenciada |
| RNF-04 | Data/hora em `TIMESTAMPTZ`; valores monetários em `NUMERIC(10,2)` |
| RNF-05 | Senhas armazenadas apenas como hash (bcrypt via extensão `pgcrypto`) |
| RNF-06 | Acesso ao banco por perfis (roles) com menor privilégio |
| RNF-07 | LGPD: coleta mínima de dados pessoais; anonimização em vez de exclusão física |
| RNF-08 | Backup diário completo; metas RPO ≤ 24 h e RTO ≤ 4 h |
| RNF-09 | Consultas principais (catálogo, progresso) indexadas; meta < 200 ms na base de teste |
| RNF-10 | Estrutura versionada em Git, pronta para o GitHub |

## 6. Regras de negócio (versão inicial)

As regras foram detalhadas e implementadas na Entrega 5 (ver [docs/05-regras-negocio-objetos.md](05-regras-negocio-objetos.md)). A coluna de implementação abaixo já mostra como ficou; a RN-16 surgiu na Entrega 5.

| ID | Regra | Implementação |
|---|---|---|
| RN-01 | Todo curso tem exatamente um instrutor responsável | FK NOT NULL |
| RN-02 | Todo curso pertence a uma categoria | FK NOT NULL |
| RN-03 | Somente cursos publicados aceitam novas matrículas | Trigger |
| RN-04 | Um aluno não pode ter duas matrículas não canceladas no mesmo curso | Índice único parcial |
| RN-05 | Status da matrícula: PENDENTE, ATIVA, CONCLUIDA, CANCELADA; só algumas transições são permitidas e CONCLUIDA/CANCELADA são finais | CHECK + Trigger |
| RN-06 | Curso gratuito gera matrícula ATIVA; curso pago só fica ATIVA após pagamento aprovado | Triggers + Procedures |
| RN-07 | O valor pago é registrado no momento da compra | Coluna em PAGAMENTO |
| RN-08 | Progresso e tentativas só em aula/questionário do curso da matrícula, com matrícula ativa | Triggers |
| RN-09 | Percentual de progresso é calculado, não armazenado | Function + View |
| RN-10 | Certificado só com 100% das aulas e nota ≥ mínima em todos os questionários (melhor tentativa) | Function + Triggers + Procedure |
| RN-11 | No máximo um certificado por matrícula, com código único | UNIQUE |
| RN-12 | Só avalia o curso quem tem matrícula ativa ou concluída; uma avaliação por matrícula; nota 1–5 | UNIQUE + CHECK + Trigger |
| RN-13 | E-mail e CPF únicos por usuário | UNIQUE |
| RN-14 | Cursos com matrículas não são excluídos, apenas arquivados | FK RESTRICT + status |
| RN-15 | Ordem de módulos e aulas é única dentro do item pai | UNIQUE composto |
| RN-16 | Matrícula em curso pago exige CPF do aluno (necessário para a cobrança); curso gratuito não exige | Trigger |

## 7. Decisões e premissas validadas

| # | Ponto | Decisão |
|---|---|---|
| D-01 | SGBD | PostgreSQL 16 |
| D-02 | Notação | MER conceitual em Peter Chen (brModelo) + Mermaid; lógico em pé-de-galinha |
| D-03 | Formato de entrega | Markdown no GitHub como fonte + PDF consolidado |
| D-04 | Modelo comercial | Compra avulsa por curso; assinatura fora do escopo |
| D-05 | Validade do acesso | Vitalícia (não existe matrícula expirada) |
| D-06 | Rematrícula | Permitida após cancelamento; o histórico é preservado |
| D-07 | Questionários | Incluídos, por módulo, guardando apenas a nota |
| D-08 | Instrutores por curso | Um único instrutor responsável |
