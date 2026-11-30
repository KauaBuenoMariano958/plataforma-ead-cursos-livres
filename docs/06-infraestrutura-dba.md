# Entrega 6 — Infraestrutura e Administração do Banco (DBA)

Até aqui o banco foi projetado e programado. Esta entrega trata de como ele **roda de verdade**: em que servidor, quem pode acessar o quê, como é feito o backup, quanto tempo leva para voltar depois de um desastre, quanto ele vai crescer e quais compromissos de disponibilidade a plataforma consegue assumir.

O grupo tentou não ficar só no papel. Tudo que aparece com número foi **medido**:

- os **perfis de acesso** foram criados (script `08`) e passaram por **59 testes** que "viram" cada perfil e tentam fazer o que ele não pode;
- o **backup e a restauração** foram ensaiados em um servidor novo, com conferência de todas as tabelas e os 185 testes do projeto rodando no banco restaurado;
- o **volume de 1 ano de operação** foi gerado (138 mil registros de progresso, 10 mil matrículas) para medir tamanho em disco e tempo das consultas. Essa medição encontrou **dois problemas de desempenho**, que foram corrigidos (seção 5).

## 1. Arquitetura

### 1.1 Visão geral

```mermaid
flowchart LR
    subgraph Internet
        A[Alunos e instrutores<br/>navegador / celular]
        V[Empregador<br/>valida certificado]
    end
    subgraph Provedor de nuvem - rede privada
        APP[Servidor da aplicação<br/>API + pool de conexões]
        DB[(PostgreSQL 16<br/>servidor do banco<br/>2 vCPU, 4 GB, SSD 40 GB)]
        BK[/Backups locais<br/>/var/backups/]
    end
    OBJ[(Armazenamento de objetos + CDN<br/>vídeos, PDFs, materiais)]
    EXT[(Cópia externa dos backups<br/>outro provedor / região)]
    EQ[Equipe: DBA, suporte, relatórios<br/>via VPN]

    A -- HTTPS --> APP
    V -- HTTPS --> APP
    A -- vídeos --> OBJ
    APP -- TLS, usuário app_ead --> DB
    EQ -- VPN + TLS --> DB
    DB -- backup.sh diário 02:00 --> BK
    BK -- cópia diária --> EXT
```

**Decisões e por quê:**

| Decisão | Motivo |
|---|---|
| **Um servidor de banco** (sem réplica) na fase 1 | O volume medido do 1º ano é 29 MB e as consultas ficam bem abaixo da meta (seção 5). Uma réplica dobraria o custo para resolver um problema que a plataforma ainda não tem. A fase 2 (seção 1.2) diz quando ela passa a valer a pena |
| **Vídeos e arquivos fora do banco** | O banco guarda só a URL (`aula.url_conteudo`, `material.url`). Vídeo no banco deixaria o backup gigante e lento, e um CDN entrega vídeo muito melhor |
| **Banco em rede privada** | A porta 5432 não é acessível pela internet. Só o servidor da aplicação e a VPN da equipe chegam nela (`infra/pg_hba.conf.exemplo`) |
| **Aplicação com pool de conexões** | Cada conexão do PostgreSQL é um processo e consome memória. 500 alunos online não precisam de 500 conexões: um pool de 20 a 50 conexões reaproveitadas atende, porque cada consulta dura milissegundos |
| **Backup fora do servidor** | Backup no mesmo disco do banco morre junto com ele. A cópia externa segue a regra 3-2-1: 3 cópias, em 2 mídias, 1 fora do local |

### 1.2 Quando evoluir (fase 2)

| Gatilho (medido pelo monitoramento) | Evolução |
|---|---|
| Perder até 24 h de dados deixa de ser aceitável (ex.: volume grande de vendas por dia) | Ligar o **arquivamento de WAL** (já preparado em `infra/postgresql.conf.exemplo`). Permite recuperar até poucos minutos antes da falha: RPO ≤ 5 min |
| Disponibilidade medida abaixo de 99,5% ou RTO de 4 h curto demais | **Réplica em espera** (streaming replication) em outra zona, pronta para assumir |
| Relatórios pesando no banco principal (CPU > 70% no horário de pico) | A mesma réplica passa a atender o perfil `ead_relatorio` (somente leitura) |
| Banco > 50% da RAM | Aumentar a RAM do servidor (escala vertical) antes de pensar em particionamento |

## 2. Perfis de acesso (segurança)

### 2.1 Princípios

1. **Menor privilégio:** cada perfil recebe só o que precisa para trabalhar. O padrão é **tudo fechado**: o script tira de `PUBLIC` o acesso ao banco, ao schema e a todas as funções.
2. **Perfis e usuários separados:** as permissões vão para **perfis** (`ead_*`, sem login). Os **usuários de login** (`*_ead`) só herdam de um perfil. Para dar acesso a uma pessoa nova, basta incluí-la no perfil, sem repetir `GRANT`.
3. **Ninguém trabalha como `postgres`:** os objetos passam a pertencer a `ead_owner`, um papel **sem login e sem superusuário**. O DBA herda o dono para alterar estrutura, mas também não é superusuário.
4. **Senhas fora do repositório:** o script cria os logins sem senha; o DBA define cada uma no servidor (`ALTER ROLE ... PASSWORD`). A senha do backup fica no `~/.pgpass` do sistema.

### 2.2 Perfis

| Perfil | Quem usa | Login | Limite de conexões | Configurações do login |
|---|---|---|---|---|
| `ead_owner` | Ninguém diretamente: é o dono dos objetos | — | — | — |
| `ead_dba` | Administrador do banco | `dba_ead` | 3 | — |
| `ead_app` | Backend da plataforma | `app_ead` | 50 | consulta cancelada após 15 s; transação parada é encerrada após 60 s |
| `ead_suporte` | Atendimento ao aluno | `suporte_ead` | 5 | consulta cancelada após 30 s |
| `ead_relatorio` | Análise e indicadores | `relatorio_ead` | 5 | consulta cancelada após 60 s; **somente leitura** |
| `ead_backup` | Rotina de backup (`backup.sh`) | `backup_ead` | 2 | — |

Os limites de tempo protegem o banco de uma consulta esquecida (um relatório mal escrito não segura recursos por horas), e o limite de conexões impede que um perfil sozinho ocupe todas as 100 conexões do servidor.

<!-- incluir: sql/08_roles_permissoes.sql#criar_papeis -->

### 2.3 Matriz de acesso

Legenda: **S** = SELECT, **I** = INSERT, **U** = UPDATE, **D** = DELETE, **X** = EXECUTE, **—** = sem acesso.

| Objeto | ead_app | ead_suporte | ead_relatorio | ead_backup | ead_dba |
|---|---|---|---|---|---|
| `usuario` | S I U | S (sem `cpf` e `senha_hash`) | — | S | tudo |
| `aluno` | S I U | S (sem `data_nascimento`) | — | S | tudo |
| `instrutor` | S I U | S | — | S | tudo |
| `categoria`, `curso`, `modulo`, `aula`, `material`, `questionario` | S I U D | S | — | S | tudo |
| `matricula`, `pagamento` | S I U | S | — | S | tudo |
| `progresso_aula`, `tentativa_questionario`, `certificado` | S I | S | — | S | tudo |
| `avaliacao_curso` | S I, U só em `nota` e `comentario` | S | — | S | tudo |
| `vw_catalogo_cursos`, `vw_progresso_matricula`, `vw_certificados_emitidos` | S | S | S | S | tudo |
| `vw_faturamento_mensal` | S | — | S | S | tudo |
| Functions `fn_*` | X | X | X (só `fn_matricula_apta_certificado`) | — | X |
| `sp_matricular_aluno`, `sp_confirmar_pagamento`, `sp_emitir_certificado` | X | — | — | — | X |
| `sp_cancelar_matricula` | X | X | — | — | X |
| `sp_anonimizar_usuario` | — | X | — | — | X |
| Criar e alterar tabelas | — | — | — | — | sim (herda `ead_owner`) |

**Por que cada escolha:**

- **A aplicação não apaga usuário, matrícula, pagamento, certificado nem progresso.** Isso é histórico (e, no caso de pagamento, obrigação fiscal). Mesmo com uma falha de segurança na aplicação (SQL injection, por exemplo), o atacante não consegue apagar esses dados com o usuário `app_ead`. Apagar só é permitido no conteúdo dos cursos, para o instrutor editar o rascunho; o `RESTRICT` das FKs continua protegendo cursos que já têm alunos.
- **A avaliação só pode ter nota e comentário alterados** (permissão por coluna): o aluno edita a própria opinião, mas não consegue "mover" a avaliação para outra matrícula.
- **O suporte não vê CPF, hash de senha nem data de nascimento** (permissão por coluna). Para atender um aluno basta nome, e-mail e telefone. Por consequência, `SELECT *` em `usuario` é recusado para o suporte; ele precisa listar as colunas.
- **O suporte não altera tabelas.** Cancelamento e anonimização só pelas procedures, que validam as regras e rodam com as permissões do dono (`SECURITY DEFINER`).
- **O relatório só enxerga views.** As views não têm e-mail, CPF nem telefone. A única função chamada por uma view (`fn_matricula_apta_certificado`) recebe `EXECUTE`.
- **O backup lê tudo e não grava nada** (papel nativo `pg_read_all_data` do PostgreSQL 14+). Se a senha dele vazar, ninguém consegue alterar dados com ela.

### 2.4 Dono dos objetos e `SECURITY DEFINER`

No PostgreSQL, quem cria o objeto é o dono e pode fazer tudo nele. Se o dono fosse o superusuário `postgres`, cada função `SECURITY DEFINER` rodaria **como superusuário**: uma falha em qualquer uma delas daria acesso ao servidor inteiro. Por isso o script transfere tabelas, views, functions e procedures para `ead_owner`, que só tem poder sobre as tabelas da plataforma.

Isso também explica um ajuste feito nesta entrega nos objetos da Entrega 5: as funções `fn_*` e as procedures `sp_cancelar_matricula` e `sp_anonimizar_usuario` passaram a ser `SECURITY DEFINER` com `search_path` fixo. Sem isso, o perfil de suporte precisaria de `UPDATE` nas tabelas para cancelar uma matrícula pela procedure. O `search_path` fixo impede que alguém crie uma tabela falsa com o mesmo nome em outro schema e "engane" a função.

<!-- incluir: sql/08_roles_permissoes.sql#transferir_dono -->

### 2.5 Permissões por perfil (trechos do script 08)

<!-- incluir: sql/08_roles_permissoes.sql#permissoes_app -->

<!-- incluir: sql/08_roles_permissoes.sql#permissoes_suporte -->

<!-- incluir: sql/08_roles_permissoes.sql#permissoes_relatorio -->

### 2.6 Outras camadas de segurança

| Camada | Medida | Onde |
|---|---|---|
| Rede | Banco só na rede privada; firewall libera a porta 5432 só para o servidor da aplicação e a VPN | `listen_addresses`, `pg_hba.conf` |
| Transporte | Conexões só com TLS 1.2+ (`hostssl`) | `postgresql.conf`, `pg_hba.conf` |
| Autenticação | `scram-sha-256` (não manda a senha pela rede); qualquer origem não listada é recusada | `pg_hba.conf` |
| Senhas dos usuários da plataforma | Hash bcrypt (pgcrypto), nunca o texto da senha | Entrega 4, RNF-05 |
| Auditoria | Log de conexões, de toda alteração de estrutura (`log_statement = 'ddl'`) e de consultas lentas | `postgresql.conf` |
| Backups | Cópia externa criptografada (ex.: `gpg` antes do envio); soma sha256 para detectar adulteração | `backup.sh` |
| Atualizações | Versões menores do PostgreSQL 16 (16.x) aplicadas na janela de manutenção mensal | seção 6 |

### 2.7 Testes dos perfis

O arquivo `testes/testes_permissoes.sql` tem **59 testes**. A técnica: dentro de uma transação, o teste executa `SET LOCAL ROLE <perfil>`, tenta o comando e confere se o banco **permitiu** ou **negou**. "Negado" só conta se o erro for de permissão (`insufficient_privilege`); qualquer outro erro reprova o teste. Isso evita que um comando com erro de digitação "passe" como se tivesse sido bloqueado.

| Grupo | Testes | Exemplos |
|---|---|---|
| Estrutura | 7 | nenhum papel é superusuário; logins não têm permissão direta; os 19 objetos e as 18 rotinas pertencem a `ead_owner` |
| `ead_app` | 19 | cadastra usuário com bcrypt; matricula pela procedure; **não** apaga pagamento; **não** dá `TRUNCATE`; **não** cria tabela |
| `ead_suporte` | 13 | vê e-mail; **não** vê CPF nem hash; cancela e anonimiza só pela procedure |
| `ead_relatorio` | 8 | lê as 4 views; **não** lê `usuario` nem `pagamento`; **não** grava |
| `ead_backup` | 4 | lê tudo, inclusive `senha_hash`; **não** grava nem apaga |
| `ead_dba` | 5 | altera estrutura; consulta sessões; **não** se promove a superusuário |
| Papel sem perfil | 3 | **não** lê tabela, view nem executa função (prova que o padrão é tudo fechado) |

```
 testes_ok | testes_falhos | total
-----------+---------------+-------
        59 |             0 |    59
```

Trecho da saída (comandos negados, com a mensagem real do PostgreSQL):

```
 20 | OK | app: NÃO apaga pagamento                       | negar | negado: permission denied for table pagamento
 26 | OK | app: NÃO anonimiza usuário                     | negar | negado: permission denied for procedure sp_anonimizar_usuario
 33 | OK | suporte: NÃO vê CPF                            | negar | negado: permission denied for table usuario
 37 | OK | suporte: NÃO altera matrícula direto           | negar | negado: permission denied for table matricula
 44 | OK | relatório: NÃO lê a tabela usuario             | negar | negado: permission denied for table usuario
 56 | OK | dba: NÃO se promove a superusuário             | negar | negado: permission denied to alter role
```

Um problema encontrado nos testes: ao tirar de `PUBLIC` o acesso ao schema, o próprio `ead_owner` deixou de conseguir conferir as chaves estrangeiras (o PostgreSQL confere a FK com as permissões do **dono da tabela**), e o script 09 falhou com `permission denied for schema public`. A correção foi dar `USAGE` no schema explicitamente ao `ead_owner`.

## 3. Backup e recuperação

### 3.1 Estratégia

| Item | Definição |
|---|---|
| Tipo | Lógico completo com `pg_dump` em formato *custom* (comprimido; permite restaurar só uma tabela) + papéis com `pg_dumpall --roles-only` |
| Frequência | Diária, às 02:00 (menor uso da plataforma), pelo `cron` |
| Retenção | 7 diários + 4 semanais (domingo) + 12 mensais (dia 1) — esquema avô-pai-filho |
| Onde | Disco local do servidor + cópia externa (outro provedor ou região), criptografada |
| Verificação automática | `pg_restore --list` logo após o dump (detecta arquivo corrompido) e soma `sha256` de cada arquivo |
| Verificação manual | **Ensaio de restauração mensal** com `tools/simular-desastre.sh` |
| Quem executa | Usuário `backup_ead` (somente leitura) |
| Metas | **RPO ≤ 24 h** e **RTO ≤ 4 h** (RNF-08) |

**RPO** (*Recovery Point Objective*) é quanto dado se pode perder: com backup diário, no pior caso perde-se o que aconteceu desde as 02:00. **RTO** (*Recovery Time Objective*) é quanto tempo a plataforma pode ficar fora até voltar.

O grupo reconhece que **24 h de perda é muito para pagamentos**. Na fase 1 isso é mitigado porque o gateway de pagamento guarda o próprio registro de cada transação: os pagamentos do dia perdido podem ser reconciliados a partir dele. Se o volume de vendas crescer, o arquivamento de WAL (fase 2) baixa o RPO para cerca de 5 minutos sem trocar a estratégia: o dump diário continua sendo a base, e o WAL guarda o que aconteceu depois dele.

**Por que `pg_dump` e não cópia dos arquivos do servidor?** Com 30 a 180 MB, o dump lógico leva segundos, funciona com o banco no ar (lê um retrato consistente sem bloquear ninguém) e pode ser restaurado em qualquer versão igual ou mais nova do PostgreSQL. A cópia física (`pg_basebackup`) só começa a compensar com bancos de dezenas de GB ou quando se usa WAL.

<!-- incluir: tools/backup.sh -->

### 3.2 Procedimento de restauração (runbook)

O script `tools/restore.sh` automatiza os passos 4 a 6. Os tempos estimados incluem o trabalho manual.

| Passo | O que fazer | Tempo estimado |
|---|---|---|
| 1 | Confirmar o incidente e avisar os usuários (página de manutenção) | 15 min |
| 2 | Subir um servidor novo com PostgreSQL 16 e os arquivos de `infra/` | 60 min |
| 3 | Baixar da cópia externa o backup mais recente e o arquivo de papéis | 15 min |
| 4 | Conferir as somas `sha256` | segundos |
| 5 | Recriar perfis e usuários (`papeis_*.sql`) | segundos |
| 6 | `pg_restore --create` + `ANALYZE` | **10 s medidos** com o volume de 1 ano |
| 7 | Definir as senhas dos logins e apontar a aplicação para o novo servidor | 20 min |
| 8 | Rodar os testes (`testes/*.sql`) e conferir as contagens | 5 min |
| 9 | Reconciliar os pagamentos do período perdido com o gateway | 60 min |
| | **Total** | **cerca de 3 h** (dentro do RTO de 4 h) |

A conta mostra que o RTO depende quase todo de **trabalho humano e provisionamento**, e não do banco: a restauração em si leva segundos. É por isso que ter o runbook escrito e ensaiado importa mais do que a ferramenta.

<!-- incluir: tools/restore.sh -->

### 3.3 Ensaio de desastre (executado)

O script `tools/simular-desastre.sh` reproduz o pior cenário, a perda total do servidor:

1. roda o `backup.sh` dentro do container `pg-ead` (o "servidor de produção");
2. copia o backup para fora do container (o "armazenamento externo");
3. sobe um PostgreSQL 16 **novo e vazio** (`pg-ead-dr`) e roda o `restore.sh`;
4. compara a quantidade de linhas das 15 tabelas nos dois servidores;
5. roda os três arquivos de testes do projeto no servidor restaurado.

Resultado real da execução:

```
== 3. servidor novo (pg-ead-dr) e restauração
soma sha256 conferida: /restauracao/plataforma_ead_2026-11-30_1720.dump
soma sha256 conferida: /restauracao/papeis_2026-11-30_1720.sql
== 4. comparação das linhas
produção:   aluno=8 aula=18 avaliacao=4 categoria=4 certificado=3 curso=5 instrutor=3 material=6 matricula=10 modulo=8 pagamento=8 progresso_aula=23 questionario=3 tentativa=5 usuario=11
restaurado: aluno=8 aula=18 avaliacao=4 categoria=4 certificado=3 curso=5 instrutor=3 material=6 matricula=10 modulo=8 pagamento=8 progresso_aula=23 questionario=3 tentativa=5 usuario=11
RESULTADO: contagens IGUAIS
fuso do banco restaurado: America/Sao_Paulo
== 5. testes no servidor restaurado
-- testes_constraints.sql   46 |  0 |  46
-- testes_permissoes.sql    59 |  0 |  59
-- testes_regras.sql        80 |  0 |  80
Tempo do backup:      6.6 s
Tempo da restauração: 10.3 s
```

Os tempos incluem iniciar o `psql` e os comandos do Docker e variam entre execuções (numa execução anterior foram 2,7 s e 6,5 s). Os testes no banco restaurado provam mais do que "os dados voltaram": provam que **constraints, triggers, functions, views, donos e permissões** voltaram iguais. O fuso horário também foi restaurado porque o `--create` recria as configurações do banco.

Esse ensaio também encontrou um problema no próprio script: na segunda execução havia **dois backups** na pasta e o script tentou restaurar os dois de uma vez. A correção foi escolher sempre o mais recente (`ls -t | head -1`), que é exatamente o que se quer num desastre real.

Com o volume de 1 ano (seção 4), o dump de 29 MB gerou um arquivo de **1,5 MB** em **3,2 s**, e a restauração completa com `ANALYZE` levou **10,0 s**.

### 3.4 Cenários de falha

| Cenário | Como recuperar | Perda de dados |
|---|---|---|
| Alguém apaga ou altera dados por engano (`UPDATE` sem `WHERE`) | Restaurar o dump da noite em um **banco paralelo** e copiar só as linhas afetadas (`pg_restore -t tabela`) | Nenhuma nas outras tabelas |
| Disco corrompido / servidor perdido | Runbook da seção 3.2 em servidor novo | Até 24 h (fase 1) |
| Senha do DBA vazada / ransomware | Cópia externa, em outro provedor e sem acesso de escrita a partir do servidor; restauração em servidor limpo | Até 24 h |
| Região inteira do provedor fora do ar | Cópia externa está em outra região/provedor | Até 24 h |
| Script de alteração de estrutura com erro | Toda mudança roda dentro de uma transação (`BEGIN ... COMMIT`) e é precedida de um backup manual | Nenhuma |

## 4. Planejamento de capacidade

### 4.1 Premissas de uso

Os números abaixo são **premissas do grupo** para uma plataforma de cursos livres que está começando, e não dados de mercado. O gerador de volume aceita uma escala (`-v escala=N`) justamente para refazer a conta se as premissas mudarem.

| Premissa | 1º ano | 2º ano | 3º ano |
|---|---|---|---|
| Novos alunos no ano | 5.000 | 10.000 | 15.000 |
| Alunos acumulados | 5.000 | 15.000 | 30.000 |
| Cursos (5 módulos × 6 aulas) | 60 | 120 | 180 |
| Matrículas por aluno | 2 | 2 | 2 |
| Alunos online no horário de pico | 10% dos ativos no mês ≈ 250 | ≈ 750 | ≈ 1.500 |

### 4.2 Volume de 1 ano: medido

O script `tools/carga_volume.sql` gerou o volume do 1º ano **passando pelos mesmos triggers da produção**: os dados respeitam todas as regras de negócio (matrícula paga só ativa com pagamento, certificado só com 100%, etc.). O tamanho de cada tabela foi lido do próprio PostgreSQL (`pg_total_relation_size`, que soma dados, índices e TOAST):

| Tabela | Linhas | Dados | Índices | Total |
|---|---|---|---|---|
| progresso_aula | 138.003 | 6.000 kB | 4.224 kB | 10.224 kB |
| tentativa_questionario | 25.490 | 1.536 kB | 1.608 kB | 3.144 kB |
| matricula | 10.001 | 1.176 kB | 1.432 kB | 2.608 kB |
| usuario | 5.040 | 896 kB | 664 kB | 1.560 kB |
| pagamento | 7.501 | 592 kB | 560 kB | 1.152 kB |
| avaliacao_curso | 4.001 | 376 kB | 272 kB | 648 kB |
| aluno | 5.000 | 280 kB | 128 kB | 408 kB |
| aula | 1.800 | 192 kB | 128 kB | 320 kB |
| certificado | 833 | 88 kB | 144 kB | 232 kB |
| demais 6 tabelas | 1.608 | 448 kB | 256 kB | 704 kB |
| **Banco inteiro** (inclui catálogo do sistema) | | | | **29 MB** |

**O que os números mostram:**

- `progresso_aula` é metade do banco: é a tabela que cresce com o **uso** (cada aula assistida), e não com o cadastro. Ela é que deve ser vigiada.
- Os índices ocupam quase o mesmo espaço que os dados em várias tabelas. É o custo das 17 FKs indexadas e das chaves únicas, e é o que deixa as consultas rápidas.
- Cada matrícula "custa" cerca de **3 kB** no total (29 MB ÷ 10 mil matrículas), contando o progresso e as tentativas que ela gera.

### 4.3 Projeção para 3 anos

Como o volume cresce com as matrículas, a projeção multiplica o medido pela quantidade acumulada de alunos:

| Item | 1º ano | 2º ano | 3º ano |
|---|---|---|---|
| Banco (dados + índices) | 29 MB (medido) | ≈ 90 MB | ≈ 180 MB |
| Um backup comprimido (≈ 5% do banco, medido) | 1,5 MB | ≈ 5 MB | ≈ 9 MB |
| 23 backups retidos (7 + 4 + 12) | ≈ 35 MB | ≈ 115 MB | ≈ 210 MB |
| WAL arquivado, se a fase 2 for ligada (estimativa: 2× o banco por mês, 7 dias retidos) | — | ≈ 45 MB | ≈ 90 MB |
| Logs (90 dias) | ≈ 1 GB | ≈ 1 GB | ≈ 1 GB |
| **Total em disco** | **≈ 1,1 GB** | **≈ 1,3 GB** | **≈ 1,5 GB** |

**Conclusão de dimensionamento:** um servidor com **2 vCPU, 4 GB de RAM e SSD de 40 GB** atende os 3 anos com folga.

- **Disco:** ≈ 1,5 GB de 40 GB. Sobra espaço para o sistema operacional, para crescer além das premissas e para restaurar um backup em banco paralelo.
- **Memória:** o banco do 3º ano (180 MB) cabe inteiro no `shared_buffers` de 1 GB. Toda leitura sai da RAM, sem ir ao disco.
- **Conexões:** 1.500 alunos no pico, com uma requisição a cada 10 s cada um, geram cerca de 150 requisições/s. Com consultas de 1 a 30 ms, um pool de 20 a 50 conexões atende. O limite de 100 conexões do servidor sobra para equipe e manutenção.
- **CPU:** o item mais caro é o login (bcrypt de propósito lento, cerca de 30 a 50 ms por login). Mesmo 1.500 logins concentrados em poucos minutos cabem em 2 vCPU.

Os parâmetros do PostgreSQL para esse servidor estão em `infra/postgresql.conf.exemplo` (apêndice), com o motivo de cada um.

## 5. Desempenho: medição e correção

### 5.1 Como foi medido

O script `tools/medir_consultas.sql` roda cada consulta principal 3 vezes com `EXPLAIN ANALYZE` no banco com volume de 1 ano. Vale a última execução, com o cache já aquecido, como em produção. A meta é a do **RNF-09: < 200 ms**.

Ambiente da medição: notebook do grupo, Docker Desktop (WSL2), 4 CPUs e 8 GB de RAM, PostgreSQL 16.16 com a configuração padrão do container (`shared_buffers` de 128 MB). É um ambiente mais fraco que o servidor proposto, então os tempos reais tendem a ser menores. Os tempos variam bastante entre execuções (é um notebook, com outros programas abertos); por isso a comparação usa a ordem de grandeza, e não o milissegundo.

### 5.2 Resultado: dois problemas encontrados

| Consulta | Antes | Depois | Meta |
|---|---|---|---|
| M1 — Catálogo (`vw_catalogo_cursos`) | **411 ms** ❌ | 27 ms ✅ | < 200 ms |
| M2 — Progresso de um aluno (`vw_progresso_matricula WHERE id_aluno = ...`) | 28 ms | 0,3 ms ✅ | < 200 ms |
| M3 — Login (e-mail + bcrypt) | 49 ms | 31 ms ✅ | < 200 ms |
| M4 — Validar certificado pelo código | 2,1 ms | 1,1 ms ✅ | < 200 ms |
| M5 — Faturamento mensal | 46 ms | 47 ms ✅ | < 200 ms |
| M6 — Registrar aula concluída (com trigger) | 108 ms | 14 ms ✅ | < 200 ms |
| M7 — Progresso de **todas** as matrículas (relatório) | **8.832 ms** ❌ | 210 ms | relatório: < 60 s |

Só M1, M2 e M7 usam as views que foram alteradas. As diferenças em M3 a M6 são variação do ambiente (o mesmo comando chegou a variar de 30 para 50 ms entre execuções seguidas), e não melhoria.

**Problema 1 — catálogo acima da meta.** O plano de execução (`EXPLAIN ANALYZE`) mostrou que os dois `LEFT JOIN LATERAL` da view eram executados **uma vez para cada curso**: 60 cursos × uma leitura inteira de `aula` e de `avaliacao_curso`. Com 4 mil avaliações, isso deu 60 × 4.001 linhas só para calcular as médias.

```
->  Aggregate (actual time=8.467..8.467 rows=1 loops=60)
      ->  Seq Scan on avaliacao_curso av (actual time=0.005..2.039 rows=4001 loops=60)
```

**Correção:** cada agregado passou a ser calculado **uma única vez**, agrupado por curso (`GROUP BY id_curso`), e depois ligado ao curso. A ideia que motivou o `LATERAL` na Entrega 5 continua valendo, porque cada agregado segue separado e não há multiplicação de linhas.

**Problema 2 — relatório de progresso com 9 a 15 segundos.** A view chamava, para cada uma das 9 mil matrículas, `fn_aulas_concluidas`, `fn_total_aulas_curso`, `fn_percentual_progresso` (que chama as duas de novo) e `fn_matricula_apta_certificado` (que também chama as duas): cerca de **7 execuções de função por linha**, cada uma com suas consultas. A troca para `SECURITY DEFINER` piorou um pouco, porque o PostgreSQL deixa de "embutir" (*inline*) funções SQL `SECURITY DEFINER` na consulta.

**Correção, em duas tentativas:**

1. Trocar as funções por contagens na própria view (`CROSS JOIN LATERAL`). O total de aulas ficou rápido (o PostgreSQL reaproveita o resultado por curso, `Memoize`). Já a contagem de aulas concluídas continuou lenta: para garantir que a aula era do curso, ela juntava `progresso_aula` com `aula` e `modulo`, e o planejador escolheu ler `aula` inteira 9 mil vezes. Uma variação com `EXISTS` piorou (**45 s**) e foi descartada.
2. Contar direto pelo índice da chave primária de `progresso_aula (id_matricula, id_aula)`, sem juntar com `aula`. Isso é seguro porque o trigger `tg_progresso_validar` (RN-08) **já garante** que todo progresso é de uma aula do curso da matrícula. A função de certificado (`fn_matricula_apta_certificado`, RN-10) continua sendo a única dona da regra, mas agora só é chamada para matrícula ATIVA com 100% das aulas.

Para garantir que a view nova não "inventa" números diferentes das funções, **dois testes foram acrescentados** em `testes_regras.sql`: um compara o percentual da view com `fn_percentual_progresso` e outro compara `pronta_para_certificado` com `fn_matricula_apta_certificado`, **em todas as matrículas**. No volume de 1 ano, as 9.142 matrículas deram 0 diferenças. Com isso, `testes_regras.sql` passou de 78 para **80 testes**.

O script `07_views.sql` foi atualizado com as duas views novas, e a documentação da Entrega 5 também.

### 5.3 Índices: conferência

Conferido nos planos de execução do volume de 1 ano. Para as consultas que ficam dentro de funções e triggers (M4 e M6), o `EXPLAIN` da chamada não mostra o plano interno; por isso as consultas internas foram conferidas separadamente.

| Consulta | Índice usado |
|---|---|
| Login por e-mail | `uq_usuario_email` |
| Matrículas do aluno | `ux_matricula_aluno_curso_ativa` (o índice único parcial começa por `id_aluno`, então serve também para essa busca) |
| Aulas concluídas da matrícula | `pk_progresso_aula` (*index only scan*: responde só com o índice, sem ler a tabela) |
| Total de aulas do curso | `uq_aula_modulo_ordem` (*index only scan*) |
| Validar certificado | `uq_certificado_codigo`, depois `pk_matricula`, `pk_usuario`, `pk_curso` |
| Trigger de progresso (matrícula e aula) | `pk_matricula`, `pk_aula` |

As tabelas `curso` (60 linhas) e `modulo` (300 linhas) são lidas inteiras (*seq scan*): com tão poucas linhas, ler a tabela é mais barato que usar o índice, e o PostgreSQL escolhe isso sozinho. Nenhum índice novo foi necessário.

## 6. Acordo de nível de serviço (SLA)

### 6.1 Compromissos

| Indicador | Meta | Como é medido |
|---|---|---|
| Disponibilidade do banco | **99,5% ao mês** (até 3 h 39 min fora do ar por mês, sem contar a janela de manutenção) | Verificação a cada 1 min (`pg_isready`) por um serviço de monitoramento externo |
| Janela de manutenção | Domingo, 03:00 às 05:00, avisada com 48 h de antecedência | — |
| RPO (perda máxima de dados) | **≤ 24 h** (fase 1); ≤ 5 min com a fase 2 | Horário do último backup válido |
| RTO (tempo máximo para voltar) | **≤ 4 h** | Runbook da seção 3.2 (estimado em 3 h) |
| Tempo das consultas de tela | **95% abaixo de 200 ms** | `pg_stat_statements` (tempo médio e máximo por consulta) |
| Backup | 100% dos dias com backup válido; ensaio de restauração mensal | Log do `backup.sh` e relatório do ensaio |

**Por que 99,5% e não 99,9%?** Com um único servidor, sem réplica, 99,9% (43 min por mês) não é honesto: só reiniciar o servidor para uma atualização de segurança já gasta boa parte disso. Para cursos livres, que o aluno assiste no próprio ritmo, algumas horas fora do ar por mês incomodam, mas não causam prejuízo grave (é diferente de uma prova online com horário marcado). Se a plataforma passar a ter atividades ao vivo, a fase 2 (réplica) é o caminho para 99,9%.

### 6.2 Atendimento a incidentes

| Severidade | Exemplo | Primeira resposta | Solução ou contorno |
|---|---|---|---|
| S1 — Crítica | Banco fora do ar; perda ou corrupção de dados | 30 min | 4 h (RTO) |
| S2 — Alta | Lentidão geral (consultas > 1 s); backup da noite falhou | 2 h | 8 h |
| S3 — Média | Um relatório lento; erro em uma funcionalidade específica | 1 dia útil | 3 dias úteis |
| S4 — Baixa | Dúvida, pedido de melhoria | 2 dias úteis | planejado |

### 6.3 Monitoramento e alertas

| Métrica | Alerta quando | Onde ver |
|---|---|---|
| Banco respondendo | 2 verificações seguidas falharem | `pg_isready` |
| Conexões em uso | > 80 de 100 | `pg_stat_activity` |
| Transação aberta há muito tempo | > 5 min | `pg_stat_activity.xact_start` |
| Consultas lentas | média de uma consulta > 200 ms | `pg_stat_statements` |
| Uso de disco | > 70% | sistema operacional |
| Taxa de acerto no cache | < 99% | `pg_stat_database` (`blks_hit` / `blks_read`) |
| Backup da noite | arquivo ausente ou `pg_restore --list` falhou | log do `backup.sh` |
| Bloqueios | espera por lock > 1 s | `log_lock_waits` |

O perfil `ead_dba` tem o papel nativo `pg_monitor`, que dá acesso a todas essas visões sem precisar de superusuário (testado na seção 2.7).

### 6.4 Rotinas do DBA

| Frequência | Tarefa |
|---|---|
| Diária | Conferir o log do backup e os alertas |
| Semanal | Revisar as consultas mais lentas no `pg_stat_statements`; conferir o crescimento de `progresso_aula` |
| Mensal | Ensaio de restauração (`simular-desastre.sh`); aplicar a versão menor mais recente do PostgreSQL 16; revisar quem está em cada perfil |
| Semestral | Refazer a projeção de capacidade com o volume real; revisar este SLA |

## 7. LGPD

### 7.1 Inventário de dados pessoais

| Dado | Onde | Finalidade | Base legal (art. 7º da Lei 13.709/2018) | Obrigatório? | Retenção |
|---|---|---|---|---|---|
| Nome, e-mail | `usuario` | Identificar o aluno, login, certificado | Execução de contrato (inc. V) | Sim | Enquanto a conta existir; anonimizado se o titular pedir |
| Senha | `usuario.senha_hash` | Autenticação | Execução de contrato | Sim (só o hash bcrypt) | Idem |
| CPF | `usuario.cpf` | Cobrança e nota fiscal de curso pago | Cumprimento de obrigação legal (inc. II) | **Só para curso pago** (RN-16) | 5 anos após o último pagamento (prazo fiscal) |
| Telefone | `usuario.telefone` | Contato do suporte | Consentimento (inc. I) | Não | Até o titular remover |
| Data de nascimento | `aluno.data_nascimento` | Identificar menor de idade (art. 14) | Cumprimento de obrigação legal | Sim | Reduzida ao ano na anonimização |
| Escolaridade | `aluno.escolaridade` | Estatística de público | Consentimento | Não | Apagada na anonimização |
| Pagamentos | `pagamento` | Controle financeiro e fiscal | Obrigação legal | — | 5 anos (prazo fiscal) |
| Progresso, notas, certificados | `progresso_aula`, `tentativa_questionario`, `certificado` | Prestar o serviço e emitir o certificado | Execução de contrato | — | Enquanto o certificado precisar ser validado |
| Avaliação do curso | `avaliacao_curso` | Qualidade dos cursos | Legítimo interesse (inc. IX) | Não | Mantida, sem identificar o autor após a anonimização |

### 7.2 Como o banco atende os princípios e direitos

| Princípio ou direito | Como o banco atende |
|---|---|
| **Necessidade / minimização** (art. 6º, III) | CPF opcional (só para curso pago), telefone e escolaridade opcionais; nenhum dado sem finalidade definida |
| **Segurança** (art. 46) | Senha em bcrypt; TLS; banco fora da internet; perfis com menor privilégio; suporte não vê CPF nem senha; relatórios só por views sem dados pessoais sensíveis |
| **Acesso e confirmação** (art. 18, I e II) | Consulta dos dados do próprio usuário pela aplicação (`ead_app`) |
| **Correção** (art. 18, III) | `UPDATE` em `usuario` pela aplicação |
| **Eliminação** (art. 18, VI) | `sp_anonimizar_usuario` (Entrega 5): remove nome, e-mail, CPF, telefone, escolaridade e biografia e reduz a data de nascimento ao ano. Os pagamentos ficam, porque a lei obriga a guardá-los (art. 16, I) |
| **Crianças e adolescentes** (art. 14) | `data_nascimento` permite identificar alunos menores (consulta C12 da Entrega 4) |
| **Registro das operações** (art. 37) | Logs de conexão e de alteração de estrutura no `postgresql.conf` |
| **Comunicação de incidente** (art. 48) | Incidente S1 com dado pessoal inclui avisar o encarregado (DPO), que avalia a comunicação à ANPD e aos titulares |

**Limitações reconhecidas:**

1. O modelo **não guarda o consentimento do responsável** por um aluno menor de idade (exigido pelo art. 14, § 1º). Identificar o menor o banco já consegue; registrar o consentimento exigiria uma tabela nova (responsável, data e forma do consentimento), que ficou fora do escopo para não mexer nas entregas anteriores.
2. Os **backups antigos** continuam tendo os dados de quem foi anonimizado até saírem da retenção (no máximo 12 meses). Isso é aceito na prática, desde que os backups sejam criptografados e nunca restaurados em produção sem reaplicar as anonimizações.

## 8. Verificação de consistência

| Conferência | Resultado |
|---|---|
| Nenhuma tabela ou coluna nova: 15 tabelas, 80 colunas e as mesmas 63 constraints e índices únicos do dicionário (Entrega 3) | ✅ |
| Objetos da Entrega 5 alterados (2 views; `SECURITY DEFINER` em 5 functions e 2 procedures) e documentação da Entrega 5 atualizada | ✅ |
| Script 08 roda depois dos 02 a 07 e antes do seed (09), e pode ser executado de novo sem erro | ✅ |
| 46 testes de constraints + 59 de permissões + 80 de regras = **185 testes** passando em PostgreSQL 16.16 limpo | ✅ |
| Backup restaurado em servidor novo: contagens iguais e todos os testes passando | ✅ |
| RNF-06 (perfis com menor privilégio), RNF-07 (LGPD), RNF-08 (backup diário, RPO e RTO) e RNF-09 (< 200 ms) atendidos e medidos | ✅ |

---

## Apêndice A — Script `sql/08_roles_permissoes.sql`

<!-- incluir: sql/08_roles_permissoes.sql -->

## Apêndice B — `tools/simular-desastre.sh`

<!-- incluir: tools/simular-desastre.sh -->

## Apêndice C — `tools/carga_volume.sql`

<!-- incluir: tools/carga_volume.sql -->

## Apêndice D — `tools/medir_consultas.sql`

<!-- incluir: tools/medir_consultas.sql -->

## Apêndice E — `infra/postgresql.conf.exemplo`

<!-- incluir: infra/postgresql.conf.exemplo -->

## Apêndice F — `infra/pg_hba.conf.exemplo`

<!-- incluir: infra/pg_hba.conf.exemplo -->

## Apêndice G — `testes/testes_permissoes.sql`

<!-- incluir: testes/testes_permissoes.sql -->
