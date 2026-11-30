# Entrega 7 — Versionamento com Git e GitHub

**Repositório:** <https://github.com/KauaBuenoMariano958/plataforma-ead-cursos-livres> (público)

O repositório reúne tudo que foi produzido nas entregas 1 a 6: documentos, diagramas, scripts SQL, testes, ferramentas de administração e os PDFs enviados no Teams. Esta entrega explica como ele está organizado, as regras que o grupo usa para trabalhar nele e como recuperar o estado exato de qualquer entrega.

## 1. Estrutura de diretórios

```
plataforma-ead-cursos-livres/
├── README.md                 apresentação, como executar, integrantes
├── .gitignore                o que NUNCA vai para o repositório
├── .gitattributes            quebras de linha padronizadas (LF)
├── .github/
│   └── pull_request_template.md   checklist de consistência de cada PR
├── docs/                     um documento por entrega (Markdown)
│   ├── 00-analise-escopo.md
│   ├── 01-modelo-conceitual.md
│   ├── 02-modelo-logico-normalizacao.md
│   ├── 03-dicionario-de-dados.md
│   ├── 04-modelo-fisico.md
│   ├── 05-regras-negocio-objetos.md
│   ├── 06-infraestrutura-dba.md
│   └── 07-versionamento.md
├── diagramas/                fontes dos diagramas em Mermaid (.mmd)
├── sql/                      scripts do banco, numerados na ordem de execução
│   ├── 01_create_database.sql
│   ├── 02_create_tables.sql
│   ├── 03_constraints_indices.sql
│   ├── 04_functions.sql
│   ├── 05_procedures.sql
│   ├── 06_triggers.sql
│   ├── 07_views.sql
│   ├── 08_roles_permissoes.sql
│   ├── 09_inserts_teste.sql
│   ├── 10_consultas_exemplo.sql
│   ├── 11_exemplos_objetos.sql
│   └── 99_drop_all.sql
├── testes/                   testes automatizados (terminam em ROLLBACK)
│   ├── testes_constraints.sql    46 testes
│   ├── testes_permissoes.sql     59 testes
│   └── testes_regras.sql         80 testes
├── tools/                    ferramentas
│   ├── executar-docker.sh        cria o banco do zero e roda os testes
│   ├── backup.sh / restore.sh    rotina de backup e restauração
│   ├── simular-desastre.sh       ensaio de recuperação
│   ├── carga_volume.sql          volume de 1 ano (capacidade)
│   ├── medir_consultas.sql       tempos das consultas principais
│   └── gerar-pdf.js              gera o PDF de cada entrega a partir do Markdown
├── infra/                    exemplos de postgresql.conf e pg_hba.conf
└── entregas/                 PDFs e pacotes .zip enviados no Teams
```

**Por que essa organização:**

- **A documentação é texto (Markdown), não Word.** O Git mostra exatamente o que mudou em cada linha (`git diff`), e o PDF é gerado a partir dela. A fonte é uma só e não existem duas versões do mesmo documento.
- **Os diagramas também são texto** (Mermaid). Mudar uma cardinalidade no MER aparece no histórico como uma linha alterada, e não como "imagem.png modificada".
- **Os scripts são numerados na ordem de execução.** Qualquer pessoa sabe a ordem sem ler instruções, e o `executar-docker.sh` simplesmente roda `01`, depois `02` a `11`. A faixa `09` a `11` é de dados e exemplos; `99` é limpeza. Isso deixa espaço para scripts novos sem renumerar os antigos.
- **Os PDFs entregues ficam versionados** em `entregas/`. Assim fica registrado exatamente o que foi enviado em cada data. Normalmente arquivo gerado não vai para o Git, mas aqui eles são o registro oficial do que o professor recebeu.

## 2. O que não vai para o repositório

O repositório é **público**, então o `.gitignore` é uma regra de segurança, e não só de organização:

```
# backups e dumps do banco: contêm dados pessoais (LGPD)
*.backup
*.dump
.backup-ensaio/

# senhas e configurações locais
.env

# arquivos do sistema e dos editores
*.log
.DS_Store
Thumbs.db
.vscode/
.idea/
```

- **Backups nunca entram**: um dump tem nome, e-mail e CPF de todos os usuários. No Git, ficariam públicos e no histórico **para sempre** (apagar o arquivo depois não tira ele dos commits antigos).
- **Nenhuma senha está nos arquivos.** O script `08` cria os usuários do banco sem senha, e o DBA define cada uma no servidor. O `backup.sh` lê a senha do `~/.pgpass` do sistema.
- **E-mail dos integrantes:** os commits usam o e-mail privado que o GitHub oferece (`...@users.noreply.github.com`), para não expor o e-mail pessoal ou de trabalho de ninguém num repositório público.

O `.gitattributes` resolve um problema comum em grupo com Windows e Linux: o Windows grava as quebras de linha como CRLF, e um script `.sh` com CRLF quebra no Linux e no Docker (`$'\r': command not found`). O repositório guarda tudo em LF, e o Git converte automaticamente.

```
* text=auto eol=lf
*.sh  text eol=lf
*.sql text eol=lf
*.pdf binary
*.zip binary
*.png binary
```

## 3. Fluxo de trabalho

### 3.1 Branches

```mermaid
gitGraph
    commit id: "estrutura e análise"
    commit id: "entrega-1" tag: "entrega-1"
    commit id: "entrega-2" tag: "entrega-2"
    commit id: "entrega-3" tag: "entrega-3"
    commit id: "entrega-4" tag: "entrega-4"
    commit id: "entrega-5" tag: "entrega-5"
    commit id: "entrega-6" tag: "entrega-6"
    branch entrega-7/versionamento
    commit id: "docs e README"
    commit id: "PDF"
    checkout main
    merge entrega-7/versionamento tag: "entrega-7"
```

| Branch | Para quê | Regra |
|---|---|---|
| `main` | Versão que funciona: o banco cria do zero e todos os testes passam | Ninguém faz commit direto; só entra por merge de uma branch revisada |
| `entrega-N/assunto` | Trabalho de uma entrega (ex.: `entrega-7/versionamento`) | Uma branch por assunto; apagada depois do merge |
| `correcao/assunto` | Correção em algo já entregue (ex.: `correcao/nome-constraint`) | Mesmo fluxo |

### 3.2 Pull request e revisão

Toda mudança entra na `main` por **pull request**, revisado por **outro integrante**:

1. Criar a branch: `git switch -c entrega-N/assunto`
2. Fazer os commits e enviar: `git push -u origin entrega-N/assunto`
3. Abrir o pull request no GitHub. O modelo (`.github/pull_request_template.md`) já traz a lista do que conferir: **quais entregas a mudança afeta**, se os testes passam e se os PDFs foram gerados de novo.
4. Um colega revisa e aprova; então é feito o merge.

O checklist do pull request existe por causa da regra mais importante do projeto: **uma tabela ou coluna não muda em um lugar só**. Se alguém acrescenta uma coluna no script `02`, o MER (Entrega 1), o modelo lógico (Entrega 2) e o dicionário (Entrega 3) precisam mudar no mesmo pull request. A revisão do colega é o momento de conferir isso.

**Proteção da `main` (configuração no GitHub):** em *Settings → Branches → Add branch protection rule*, para a branch `main`, marcar *Require a pull request before merging* e *Require approvals* (1 aprovação). Assim o próprio GitHub impede commit direto na `main`.

### 3.3 Mensagens de commit

O grupo usa o padrão **Conventional Commits**, em português:

```
tipo(escopo): resumo no imperativo, em até ~70 caracteres

Corpo opcional explicando O PORQUÊ da mudança (o "o quê" o diff já mostra).
```

| Tipo | Quando usar | Exemplo do projeto |
|---|---|---|
| `feat` | Funcionalidade nova no banco | `feat(entrega-5): regras de negócio em functions, procedures, triggers e views` |
| `fix` | Correção de erro | `fix(sql): ead_owner precisa de USAGE no schema para conferir FKs` |
| `docs` | Só documentação | `docs(entrega-3): dicionário de dados e glossário` |
| `test` | Só testes | `test: compara a view de progresso com as funções` |
| `perf` | Desempenho | `perf(views): agregar o catálogo uma vez por curso` |
| `chore` | Organização, configuração | `chore: estrutura do projeto e análise do cenário` |

O escopo diz qual parte mudou (`entrega-4`, `sql`, `testes`, `views`...). Com isso, `git log --oneline` vira um resumo legível do projeto.

### 3.4 Tags: uma por entrega

Cada entrega tem uma **tag anotada** apontando para o commit que foi enviado ao professor:

| Tag | Conteúdo |
|---|---|
| `entrega-1` | Modelo Conceitual (MER) |
| `entrega-2` | Modelo Lógico e Normalização |
| `entrega-3` | Dicionário de Dados e Glossário |
| `entrega-4` | Modelo Físico |
| `entrega-5` | Regras de Negócio e Objetos Programáveis |
| `entrega-6` | Infraestrutura e DBA |
| `entrega-7` | Versionamento |

Para ver o projeto exatamente como estava numa entrega:

```bash
git tag -n1                     # lista as tags com a descrição
git switch --detach entrega-4   # volta os arquivos para a Entrega 4
git switch main                 # volta para a versão atual
git diff entrega-4 entrega-6 -- sql/   # o que mudou nos scripts entre duas entregas
```

No GitHub, as tags aparecem em *Releases/Tags* e cada uma pode ser baixada como `.zip`.

## 4. Como versionar mudanças no banco

Neste projeto acadêmico, os scripts **criam o banco do zero**: para testar uma mudança, basta editar o script e rodar `executar-docker.sh`, que apaga o container e recria tudo. Isso funciona porque o banco é descartável.

Em produção não dá para fazer isso, porque o banco tem dados. O grupo deixa registrado como o projeto evoluiria:

- Cada mudança vira um **script de migração novo, que nunca é editado depois de aplicado**, com número de versão no nome (padrão usado por ferramentas como Flyway): `sql/migracoes/V2__reescreve_views_catalogo_progresso.sql`.
- Uma tabela de controle no banco registra quais migrações já rodaram, e cada uma roda uma única vez.
- O exemplo real deste projeto: a correção de desempenho da Entrega 6 alterou duas views. Em produção, seria uma migração com os dois `CREATE OR REPLACE VIEW`, aplicada sem apagar nenhum dado.

## 5. Como um integrante começa

```bash
git clone https://github.com/KauaBuenoMariano958/plataforma-ead-cursos-livres.git
cd plataforma-ead-cursos-livres
git config user.email "ID+usuario@users.noreply.github.com"   # e-mail privado do GitHub
bash tools/executar-docker.sh      # banco pronto em localhost:5432 + 185 testes
```

Pré-requisitos: Git e Docker Desktop. No Windows, os comandos rodam no **Git Bash**. Para gerar um PDF: `node tools/gerar-pdf.js docs/arquivo.md entregas/Saida.pdf "Título"` (precisa de Node.js e Microsoft Edge ou Chrome).

**Acesso:** o repositório é público, então qualquer pessoa (inclusive o professor) consegue ver e clonar sem convite. Para **enviar** alterações, o integrante precisa ser colaborador (*Settings → Collaborators*). Um dos colegas já foi adicionado, e o outro será incluído assim que criar a conta.

## 6. Histórico real

```
*   (main, tag: entrega-7) merge da branch entrega-7/versionamento
|\
| * docs(entrega-7): documento de versionamento e PDF
| * chore: modelo de pull request e README com o fluxo de trabalho
|/
* 0517a11 (tag: entrega-6) feat(entrega-6): perfis de acesso, backup, capacidade, SLA e LGPD
* 0366b93 (tag: entrega-5) feat(entrega-5): regras de negócio em functions, procedures, triggers e views
* 2999ea4 (tag: entrega-4) feat(entrega-4): modelo físico em PostgreSQL 16
* 4024ecb (tag: entrega-3) docs(entrega-3): dicionário de dados e glossário
* 3f84bd4 (tag: entrega-2) docs(entrega-2): modelo lógico e normalização
* 655066b (tag: entrega-1) docs(entrega-1): modelo conceitual (MER)
* 8aadfaf chore: estrutura do projeto e análise do cenário
```

**Uma observação honesta sobre esse histórico:** o grupo começou a usar o Git **depois** de produzir as entregas 1 a 6, e não desde o primeiro dia. Os commits de cada entrega foram organizados no final, agrupando os arquivos de cada uma. Por isso eles têm datas próximas, e cada tag mostra os arquivos daquela entrega **na versão final**, já com as correções feitas depois (por exemplo, as views reescritas na Entrega 6 aparecem desde a tag `entrega-5`). A Entrega 7 já foi feita no fluxo descrito acima: branch própria e merge na `main`. Essa é a principal lição do grupo nesta entrega: **o repositório deve ser criado antes da primeira linha**. Assim o histórico mostra a evolução real, inclusive as correções, como a do desempenho das views, que teria ficado registrada como um commit `perf` próprio.

## 7. Verificação de consistência

| Conferência | Resultado |
|---|---|
| Todos os arquivos das entregas 1 a 6 estão no repositório (documentos, diagramas, 12 scripts SQL, 3 arquivos de teste, ferramentas, infra e PDFs) | ✅ |
| Nenhum backup, senha ou arquivo `.env` versionado | ✅ |
| Tags `entrega-1` a `entrega-7` publicadas no GitHub | ✅ |
| O clone do repositório cria o banco do zero e passa nos 185 testes (`executar-docker.sh`) | ✅ |
| README com objetivo, estrutura, como executar, link do repositório e integrantes | ✅ |
