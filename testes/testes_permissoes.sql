-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- testes/testes_permissoes.sql
-- Testes dos perfis de acesso da Entrega 6 (script 08).
--
-- Cada teste "vira" um perfil com SET ROLE, tenta um comando e confere se
-- o banco PERMITIU ou NEGOU, conforme a matriz de acesso da documentação.
-- Negado só conta se o erro for de permissão (insufficient_privilege);
-- qualquer outro erro é falha do teste.
-- Tudo termina em ROLLBACK: nada é gravado.
--
-- Executar como postgres depois dos scripts 01 a 09:
--   psql -U postgres -d plataforma_ead -f testes/testes_permissoes.sql
-- =====================================================================

BEGIN;

CREATE TEMP TABLE resultado_teste (
    id        SERIAL,
    teste     TEXT,
    esperado  TEXT,
    obtido    TEXT,
    passou    BOOLEAN
);

-- Executa p_sql como p_papel e confere se foi permitido (TRUE) ou negado (FALSE).
-- O SET LOCAL ROLE é desfeito junto com o bloco, então o registro do
-- resultado é gravado de volta como postgres.
CREATE PROCEDURE pg_temp.permissao(p_teste TEXT, p_papel TEXT, p_sql TEXT, p_permitido BOOLEAN)
LANGUAGE plpgsql AS $$
DECLARE
    v_mensagem TEXT;
    v_esperado TEXT := CASE WHEN p_permitido THEN 'permitir' ELSE 'negar' END;
BEGIN
    BEGIN
        EXECUTE format('SET LOCAL ROLE %I', p_papel);
        EXECUTE p_sql;
        RAISE EXCEPTION USING ERRCODE = 'TT004', MESSAGE = 'executado';
    EXCEPTION
        WHEN SQLSTATE 'TT004' THEN
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, v_esperado, 'permitido', p_permitido);
        WHEN insufficient_privilege THEN
            GET STACKED DIAGNOSTICS v_mensagem = MESSAGE_TEXT;
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, v_esperado, 'negado: ' || v_mensagem, NOT p_permitido);
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS v_mensagem = MESSAGE_TEXT;
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, v_esperado, 'outro erro: ' || v_mensagem, FALSE);
    END;
END $$;

-- Confere uma informação do catálogo (executado como postgres).
CREATE PROCEDURE pg_temp.confere(p_teste TEXT, p_consulta TEXT, p_esperado TEXT)
LANGUAGE plpgsql AS $$
DECLARE
    v_valor TEXT;
BEGIN
    EXECUTE p_consulta INTO v_valor;
    INSERT INTO resultado_teste (teste, esperado, obtido, passou)
    VALUES (p_teste, p_esperado, COALESCE(v_valor, 'NULL'), COALESCE(v_valor, 'NULL') = p_esperado);
END $$;

-- ---------------------------------------------------------------------
-- ESTRUTURA DOS PERFIS (catálogo)
-- ---------------------------------------------------------------------
CALL pg_temp.confere('Nenhum papel do projeto é superusuário',
 $q$SELECT COUNT(*)::text FROM pg_roles WHERE (rolname LIKE 'ead\_%' OR rolname LIKE '%\_ead') AND rolsuper$q$, '0');
CALL pg_temp.confere('Perfis (ead_*) não fazem login',
 $q$SELECT COUNT(*)::text FROM pg_roles WHERE rolname LIKE 'ead\_%' AND rolcanlogin$q$, '0');
CALL pg_temp.confere('Usuários de login não recebem permissão direta em tabela (só herdam do perfil)',
 $q$SELECT COUNT(*)::text FROM information_schema.role_table_grants WHERE grantee LIKE '%\_ead'$q$, '0');
CALL pg_temp.confere('Todas as 15 tabelas e 4 views pertencem a ead_owner',
 $q$SELECT COUNT(*)::text FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relkind IN ('r','v') AND pg_get_userbyid(c.relowner) = 'ead_owner'$q$, '19');
CALL pg_temp.confere('Functions e procedures do projeto pertencem a ead_owner',
 $q$SELECT COUNT(*)::text FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND (p.proname LIKE 'fn\_%' OR p.proname LIKE 'sp\_%' OR p.proname LIKE 'tg\_%')
      AND pg_get_userbyid(p.proowner) = 'ead_owner'$q$, '18');
CALL pg_temp.confere('PUBLIC não conecta no banco',
 $q$SELECT has_database_privilege('public', 'plataforma_ead', 'CONNECT')::text$q$, 'false');
CALL pg_temp.confere('Login do relatório abre transações somente leitura',
 $q$SELECT (COALESCE((SELECT array_to_string(setconfig, ',') FROM pg_db_role_setting s JOIN pg_roles r ON r.oid = s.setrole
    WHERE r.rolname = 'relatorio_ead'), '') LIKE '%default_transaction_read_only=on%')::text$q$, 'true');

-- ---------------------------------------------------------------------
-- ead_app — backend da plataforma
-- ---------------------------------------------------------------------
CALL pg_temp.permissao('app: consulta usuários', 'ead_app',
 $q$SELECT COUNT(*) FROM usuario$q$, TRUE);
CALL pg_temp.permissao('app: cadastra usuário com senha bcrypt (IDENTITY + pgcrypto)', 'ead_app',
 $q$INSERT INTO usuario (nome, email, senha_hash) VALUES ('Novo', 'novo@email.com', crypt('Senha@123', gen_salt('bf', 8)))$q$, TRUE);
CALL pg_temp.permissao('app: login conferindo o hash', 'ead_app',
 $q$SELECT id_usuario FROM usuario WHERE email = 'ana.souza@email.com' AND senha_hash = crypt('Senha@123', senha_hash)$q$, TRUE);
CALL pg_temp.permissao('app: matricula pela procedure (os triggers rodam junto)', 'ead_app',
 $q$CALL sp_matricular_aluno(8, 1, 'PIX', NULL)$q$, TRUE);
CALL pg_temp.permissao('app: confirma pagamento (trigger ativa a matrícula)', 'ead_app',
 $q$CALL sp_confirmar_pagamento(4, TRUE)$q$, TRUE);
CALL pg_temp.permissao('app: emite certificado', 'ead_app',
 $q$CALL sp_emitir_certificado(1, NULL)$q$, TRUE);
CALL pg_temp.permissao('app: registra progresso', 'ead_app',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3, 4)$q$, TRUE);
CALL pg_temp.permissao('app: aluno edita nota e comentário da avaliação', 'ead_app',
 $q$UPDATE avaliacao_curso SET nota = 4, comentario = 'Mudei de ideia' WHERE id_matricula = 1$q$, TRUE);
CALL pg_temp.permissao('app: apaga aula de curso em rascunho', 'ead_app',
 $q$DELETE FROM aula WHERE id_aula = 15$q$, TRUE);
CALL pg_temp.permissao('app: lê as views', 'ead_app',
 $q$SELECT COUNT(*) FROM vw_progresso_matricula$q$, TRUE);
CALL pg_temp.permissao('app: NÃO apaga usuário', 'ead_app',
 $q$DELETE FROM usuario WHERE id_usuario = 11$q$, FALSE);
CALL pg_temp.permissao('app: NÃO apaga matrícula', 'ead_app',
 $q$DELETE FROM matricula WHERE id_matricula = 10$q$, FALSE);
CALL pg_temp.permissao('app: NÃO apaga pagamento', 'ead_app',
 $q$DELETE FROM pagamento WHERE id_pagamento = 1$q$, FALSE);
CALL pg_temp.permissao('app: NÃO altera certificado emitido', 'ead_app',
 $q$UPDATE certificado SET data_emissao = now() WHERE id_matricula = 1$q$, FALSE);
CALL pg_temp.permissao('app: NÃO apaga histórico de progresso', 'ead_app',
 $q$DELETE FROM progresso_aula WHERE id_matricula = 1$q$, FALSE);
CALL pg_temp.permissao('app: NÃO move avaliação para outra matrícula (permissão por coluna)', 'ead_app',
 $q$UPDATE avaliacao_curso SET id_matricula = 3 WHERE id_matricula = 1$q$, FALSE);
CALL pg_temp.permissao('app: NÃO esvazia tabela (TRUNCATE)', 'ead_app',
 $q$TRUNCATE pagamento CASCADE$q$, FALSE);
CALL pg_temp.permissao('app: NÃO cria tabela', 'ead_app',
 $q$CREATE TABLE teste_app (id INTEGER)$q$, FALSE);
CALL pg_temp.permissao('app: NÃO anonimiza usuário', 'ead_app',
 $q$CALL sp_anonimizar_usuario(5)$q$, FALSE);

-- ---------------------------------------------------------------------
-- ead_suporte — atendimento
-- ---------------------------------------------------------------------
CALL pg_temp.permissao('suporte: consulta nome, e-mail e telefone', 'ead_suporte',
 $q$SELECT nome, email, telefone FROM usuario$q$, TRUE);
CALL pg_temp.permissao('suporte: consulta pagamentos', 'ead_suporte',
 $q$SELECT * FROM pagamento$q$, TRUE);
CALL pg_temp.permissao('suporte: consulta progresso pela view', 'ead_suporte',
 $q$SELECT * FROM vw_progresso_matricula$q$, TRUE);
CALL pg_temp.permissao('suporte: valida certificado', 'ead_suporte',
 $q$SELECT * FROM fn_validar_certificado('00000000-0000-0000-0000-000000000000')$q$, TRUE);
CALL pg_temp.permissao('suporte: cancela matrícula pela procedure', 'ead_suporte',
 $q$CALL sp_cancelar_matricula(5)$q$, TRUE);
CALL pg_temp.permissao('suporte: anonimiza usuário pela procedure (LGPD)', 'ead_suporte',
 $q$CALL sp_anonimizar_usuario(6)$q$, TRUE);
CALL pg_temp.permissao('suporte: NÃO vê CPF', 'ead_suporte',
 $q$SELECT cpf FROM usuario$q$, FALSE);
CALL pg_temp.permissao('suporte: NÃO vê hash de senha', 'ead_suporte',
 $q$SELECT senha_hash FROM usuario$q$, FALSE);
CALL pg_temp.permissao('suporte: NÃO faz SELECT * em usuario (inclui colunas proibidas)', 'ead_suporte',
 $q$SELECT * FROM usuario$q$, FALSE);
CALL pg_temp.permissao('suporte: NÃO vê data de nascimento', 'ead_suporte',
 $q$SELECT data_nascimento FROM aluno$q$, FALSE);
CALL pg_temp.permissao('suporte: NÃO altera matrícula direto (só pela procedure)', 'ead_suporte',
 $q$UPDATE matricula SET status = 'CANCELADA' WHERE id_matricula = 5$q$, FALSE);
CALL pg_temp.permissao('suporte: NÃO emite certificado', 'ead_suporte',
 $q$CALL sp_emitir_certificado(1, NULL)$q$, FALSE);
CALL pg_temp.permissao('suporte: NÃO matricula aluno', 'ead_suporte',
 $q$CALL sp_matricular_aluno(8, 1, 'PIX', NULL)$q$, FALSE);

-- ---------------------------------------------------------------------
-- ead_relatorio — indicadores (somente views)
-- ---------------------------------------------------------------------
CALL pg_temp.permissao('relatório: lê o catálogo', 'ead_relatorio',
 $q$SELECT * FROM vw_catalogo_cursos$q$, TRUE);
CALL pg_temp.permissao('relatório: lê o progresso (functions SECURITY DEFINER)', 'ead_relatorio',
 $q$SELECT * FROM vw_progresso_matricula$q$, TRUE);
CALL pg_temp.permissao('relatório: lê o faturamento', 'ead_relatorio',
 $q$SELECT * FROM vw_faturamento_mensal$q$, TRUE);
CALL pg_temp.permissao('relatório: lê os certificados', 'ead_relatorio',
 $q$SELECT * FROM vw_certificados_emitidos$q$, TRUE);
CALL pg_temp.permissao('relatório: NÃO lê a tabela usuario', 'ead_relatorio',
 $q$SELECT nome FROM usuario$q$, FALSE);
CALL pg_temp.permissao('relatório: NÃO lê a tabela pagamento', 'ead_relatorio',
 $q$SELECT valor FROM pagamento$q$, FALSE);
CALL pg_temp.permissao('relatório: NÃO grava nada', 'ead_relatorio',
 $q$INSERT INTO categoria (nome) VALUES ('Nova')$q$, FALSE);
CALL pg_temp.permissao('relatório: NÃO executa procedure', 'ead_relatorio',
 $q$CALL sp_cancelar_matricula(5)$q$, FALSE);

-- ---------------------------------------------------------------------
-- ead_backup — leitura total, nenhuma escrita
-- ---------------------------------------------------------------------
CALL pg_temp.permissao('backup: lê todas as tabelas, inclusive senha_hash', 'ead_backup',
 $q$SELECT senha_hash, cpf FROM usuario$q$, TRUE);
CALL pg_temp.permissao('backup: lê pagamentos', 'ead_backup',
 $q$SELECT * FROM pagamento$q$, TRUE);
CALL pg_temp.permissao('backup: NÃO grava', 'ead_backup',
 $q$INSERT INTO categoria (nome) VALUES ('Nova')$q$, FALSE);
CALL pg_temp.permissao('backup: NÃO apaga', 'ead_backup',
 $q$DELETE FROM avaliacao_curso WHERE id_matricula = 10$q$, FALSE);

-- ---------------------------------------------------------------------
-- ead_dba — administração sem superusuário
-- ---------------------------------------------------------------------
CALL pg_temp.permissao('dba: altera estrutura (herda o dono ead_owner)', 'ead_dba',
 $q$ALTER TABLE categoria ADD COLUMN coluna_teste INTEGER$q$, TRUE);
CALL pg_temp.permissao('dba: cria tabela nova', 'ead_dba',
 $q$CREATE TABLE teste_dba (id INTEGER)$q$, TRUE);
CALL pg_temp.permissao('dba: corrige dado direto', 'ead_dba',
 $q$DELETE FROM avaliacao_curso WHERE id_matricula = 10$q$, TRUE);
CALL pg_temp.permissao('dba: consulta sessões ativas (pg_monitor)', 'ead_dba',
 $q$SELECT query FROM pg_stat_activity$q$, TRUE);
CALL pg_temp.permissao('dba: NÃO se promove a superusuário', 'ead_dba',
 $q$ALTER ROLE ead_dba SUPERUSER$q$, FALSE);

-- ---------------------------------------------------------------------
-- PAPEL SEM PERFIL — prova que o padrão é "tudo fechado"
-- ---------------------------------------------------------------------
CREATE ROLE ead_teste_sem_perfil NOLOGIN;   -- desfeito pelo ROLLBACK final
CALL pg_temp.permissao('sem perfil: NÃO lê tabela', 'ead_teste_sem_perfil',
 $q$SELECT * FROM public.categoria$q$, FALSE);
CALL pg_temp.permissao('sem perfil: NÃO lê view', 'ead_teste_sem_perfil',
 $q$SELECT * FROM public.vw_catalogo_cursos$q$, FALSE);
CALL pg_temp.permissao('sem perfil: NÃO executa função', 'ead_teste_sem_perfil',
 $q$SELECT public.fn_total_aulas_curso(1)$q$, FALSE);

-- ---------------------------------------------------------------------
-- RESULTADO
-- ---------------------------------------------------------------------
SELECT id, CASE WHEN passou THEN 'OK' ELSE 'FALHOU' END AS resultado, teste, esperado, obtido
FROM resultado_teste ORDER BY id;

SELECT COUNT(*) FILTER (WHERE passou)     AS testes_ok,
       COUNT(*) FILTER (WHERE NOT passou) AS testes_falhos,
       COUNT(*)                           AS total
FROM resultado_teste;

ROLLBACK;
