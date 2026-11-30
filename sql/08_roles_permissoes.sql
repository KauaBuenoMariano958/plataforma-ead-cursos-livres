-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 08_roles_permissoes.sql
-- Perfis de acesso com menor privilégio (Entrega 6, RNF-06).
-- Executar como superusuário (postgres), conectado ao banco plataforma_ead,
-- depois dos scripts 02 a 07. Pode ser executado de novo sem erro.
--
-- Ideia geral:
--   * PERFIS (grupos, NOLOGIN) recebem as permissões;
--   * USUÁRIOS DE LOGIN só herdam de um perfil e não recebem nada direto;
--   * os objetos passam a pertencer a ead_owner, um papel sem login e sem
--     superusuário. Ninguém usa o postgres no dia a dia.
--
-- As senhas NÃO ficam neste arquivo (ele vai para o GitHub). O DBA define
-- cada uma depois, fora do repositório:
--   ALTER ROLE app_ead PASSWORD '...';
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Perfis (grupos) e usuários de login
--    Papéis valem para o servidor inteiro, por isso o IF NOT EXISTS.
-- ---------------------------------------------------------------------
-- [inicio: criar_papeis]
DO $$
DECLARE
    v_papel TEXT;
BEGIN
    -- perfis: não fazem login
    FOREACH v_papel IN ARRAY ARRAY['ead_owner', 'ead_dba', 'ead_app', 'ead_suporte', 'ead_relatorio', 'ead_backup'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_papel) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', v_papel);
        END IF;
    END LOOP;

    -- usuários de login: um por sistema/pessoa, cada um em um perfil
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'dba_ead') THEN
        CREATE ROLE dba_ead       LOGIN CONNECTION LIMIT 3  IN ROLE ead_dba;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_ead') THEN
        CREATE ROLE app_ead       LOGIN CONNECTION LIMIT 50 IN ROLE ead_app;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'suporte_ead') THEN
        CREATE ROLE suporte_ead   LOGIN CONNECTION LIMIT 5  IN ROLE ead_suporte;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'relatorio_ead') THEN
        CREATE ROLE relatorio_ead LOGIN CONNECTION LIMIT 5  IN ROLE ead_relatorio;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'backup_ead') THEN
        CREATE ROLE backup_ead    LOGIN CONNECTION LIMIT 2  IN ROLE ead_backup;
    END IF;
END $$;
-- [fim: criar_papeis]

-- O DBA pode "virar" dono para fazer alterações de estrutura (SET ROLE ead_owner)
GRANT ead_owner TO ead_dba;
-- Funções nativas de monitoramento e para encerrar sessões travadas
GRANT pg_monitor, pg_signal_backend TO ead_dba;
-- Backup: papel nativo do PostgreSQL 14+ que lê todas as tabelas, sem escrever nada
GRANT pg_read_all_data TO ead_backup;

-- Limites por usuário de login (as configurações valem para o login, não para o grupo)
ALTER ROLE app_ead       SET statement_timeout = '15s';
ALTER ROLE app_ead       SET idle_in_transaction_session_timeout = '60s';
ALTER ROLE suporte_ead   SET statement_timeout = '30s';
ALTER ROLE relatorio_ead SET statement_timeout = '60s';
ALTER ROLE relatorio_ead SET default_transaction_read_only = on;

-- ---------------------------------------------------------------------
-- 2. Dono dos objetos: ead_owner (em vez do superusuário postgres)
--    As funções SECURITY DEFINER passam a rodar como ead_owner, que não é
--    superusuário: se uma delas tivesse uma falha, o estrago ficaria
--    limitado às tabelas da plataforma.
--    Objetos da extensão pgcrypto continuam do postgres.
-- ---------------------------------------------------------------------
-- [inicio: transferir_dono]
DO $$
DECLARE
    r RECORD;
BEGIN
    -- tabelas e views (as sequências IDENTITY acompanham a tabela)
    FOR r IN
        SELECT c.relname, c.relkind
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public' AND c.relkind IN ('r', 'v')
    LOOP
        EXECUTE format('ALTER %s public.%I OWNER TO ead_owner',
                       CASE r.relkind WHEN 'v' THEN 'VIEW' ELSE 'TABLE' END, r.relname);
    END LOOP;

    -- functions e procedures do projeto (ignora as que pertencem a extensões)
    FOR r IN
        SELECT p.oid::regprocedure AS assinatura, p.prokind
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND NOT EXISTS (SELECT 1 FROM pg_depend d
                          WHERE d.objid = p.oid AND d.deptype = 'e')
    LOOP
        EXECUTE format('ALTER %s %s OWNER TO ead_owner',
                       CASE r.prokind WHEN 'p' THEN 'PROCEDURE' ELSE 'FUNCTION' END, r.assinatura);
    END LOOP;
END $$;
-- [fim: transferir_dono]

-- sp_anonimizar_usuario (dono ead_owner) gera hash com crypt()
GRANT EXECUTE ON FUNCTION crypt(TEXT, TEXT), gen_salt(TEXT), gen_salt(TEXT, INTEGER) TO ead_owner;

-- ---------------------------------------------------------------------
-- 3. Fechar o acesso padrão
--    Por padrão, qualquer usuário (PUBLIC) conecta no banco e executa
--    qualquer função. Tiramos isso e liberamos só o que cada perfil precisa.
-- ---------------------------------------------------------------------
REVOKE ALL ON DATABASE plataforma_ead FROM PUBLIC;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS  IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL PROCEDURES IN SCHEMA public FROM PUBLIC;
-- funções criadas no futuro pelo dono também nascem fechadas
ALTER DEFAULT PRIVILEGES FOR ROLE ead_owner IN SCHEMA public REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

-- o dono pode criar objetos novos (o DBA faz isso com SET ROLE ead_owner ou por herança)
GRANT USAGE, CREATE ON SCHEMA public TO ead_owner;   -- USAGE também: as FKs são conferidas como o dono da tabela

GRANT CONNECT ON DATABASE plataforma_ead TO ead_dba, ead_app, ead_suporte, ead_relatorio, ead_backup;
GRANT USAGE   ON SCHEMA public           TO ead_dba, ead_app, ead_suporte, ead_relatorio, ead_backup;

-- ---------------------------------------------------------------------
-- 4. ead_dba — administração do dia a dia (sem ser superusuário)
-- ---------------------------------------------------------------------
GRANT ALL ON ALL TABLES    IN SCHEMA public TO ead_dba;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO ead_dba;
GRANT EXECUTE ON ALL FUNCTIONS  IN SCHEMA public TO ead_dba;
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA public TO ead_dba;

-- ---------------------------------------------------------------------
-- 5. ead_app — backend da plataforma
--    Pode ler e gravar o que o sistema usa, mas NÃO pode apagar usuário,
--    matrícula, pagamento, certificado nem histórico de progresso.
--    DELETE só no conteúdo do curso (o instrutor edita o rascunho);
--    o RESTRICT das FKs continua protegendo curso que já tem aluno.
-- ---------------------------------------------------------------------
-- [inicio: permissoes_app]
GRANT SELECT, INSERT, UPDATE         ON usuario, aluno, instrutor                    TO ead_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON categoria, curso, modulo, aula,
                                        material, questionario                       TO ead_app;
GRANT SELECT, INSERT, UPDATE         ON matricula, pagamento                         TO ead_app;
GRANT SELECT, INSERT                 ON progresso_aula, tentativa_questionario,
                                        certificado, avaliacao_curso                 TO ead_app;
GRANT UPDATE (nota, comentario)      ON avaliacao_curso                              TO ead_app;  -- aluno edita a própria avaliação
GRANT SELECT ON vw_catalogo_cursos, vw_progresso_matricula,
                vw_certificados_emitidos, vw_faturamento_mensal                      TO ead_app;
GRANT EXECUTE ON ALL FUNCTIONS  IN SCHEMA public TO ead_app;   -- fn_* e funções do pgcrypto (login, cadastro)
GRANT EXECUTE ON PROCEDURE sp_matricular_aluno(INTEGER, INTEGER, VARCHAR, INTEGER),
                           sp_confirmar_pagamento(INTEGER, BOOLEAN),
                           sp_cancelar_matricula(INTEGER),
                           sp_emitir_certificado(INTEGER, UUID)              TO ead_app;
-- sp_anonimizar_usuario fica de fora: anonimizar é decisão do suporte/DBA, não do sistema
-- [fim: permissoes_app]

-- ---------------------------------------------------------------------
-- 6. ead_suporte — atendimento ao aluno
--    Consulta tudo que precisa para atender, mas NÃO vê CPF nem hash de
--    senha (permissão por coluna) e não altera tabela nenhuma diretamente:
--    cancelamento e anonimização só pelas procedures.
-- ---------------------------------------------------------------------
-- [inicio: permissoes_suporte]
GRANT SELECT (id_usuario, nome, email, telefone, administrador, ativo, data_cadastro) ON usuario TO ead_suporte;
GRANT SELECT (id_usuario, escolaridade) ON aluno TO ead_suporte;      -- sem data de nascimento
GRANT SELECT ON instrutor, categoria, curso, modulo, aula, material, questionario,
                matricula, progresso_aula, tentativa_questionario, pagamento,
                certificado, avaliacao_curso                                  TO ead_suporte;
GRANT SELECT ON vw_catalogo_cursos, vw_progresso_matricula, vw_certificados_emitidos TO ead_suporte;
GRANT EXECUTE ON FUNCTION fn_total_aulas_curso(INTEGER), fn_aulas_concluidas(INTEGER),
                          fn_percentual_progresso(INTEGER), fn_matricula_apta_certificado(INTEGER),
                          fn_validar_certificado(UUID)                         TO ead_suporte;
GRANT EXECUTE ON PROCEDURE sp_cancelar_matricula(INTEGER),
                           sp_anonimizar_usuario(INTEGER)                      TO ead_suporte;
-- [fim: permissoes_suporte]

-- ---------------------------------------------------------------------
-- 7. ead_relatorio — análise e indicadores (somente leitura, somente views)
--    Não enxerga nenhuma tabela: só as views, que não têm dado pessoal
--    sensível. A única função chamada por uma view (fn_matricula_apta_certificado,
--    em vw_progresso_matricula) precisa de EXECUTE.
-- ---------------------------------------------------------------------
-- [inicio: permissoes_relatorio]
GRANT SELECT ON vw_catalogo_cursos, vw_progresso_matricula,
                vw_certificados_emitidos, vw_faturamento_mensal       TO ead_relatorio;
GRANT EXECUTE ON FUNCTION fn_matricula_apta_certificado(INTEGER)      TO ead_relatorio;
-- [fim: permissoes_relatorio]

-- ead_backup não recebe nada aqui: pg_read_all_data (seção 1) já cobre a leitura.
