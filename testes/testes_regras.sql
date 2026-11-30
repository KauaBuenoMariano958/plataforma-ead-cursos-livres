-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- testes/testes_regras.sql
-- Testes das regras de negócio da Entrega 5: functions, procedures,
-- triggers e views.
--
-- Três tipos de teste:
--   deve_falhar  tenta violar a regra; passa se o erro citar a regra certa
--   deve_aceitar o caminho feliz; passa se o comando for aceito
--   deve_ser     faz um preparo e confere o resultado de uma consulta
-- Cada teste é desfeito logo depois e o script termina com ROLLBACK:
-- nada é gravado no banco.
--
-- Executar depois dos scripts 01 a 09:
--   psql -U postgres -d plataforma_ead -f testes/testes_regras.sql
--
-- Os ids usados (matrícula 3 = Caio/SQL, 5 = Gustavo/Excel pendente...)
-- vêm do script 09, executado em banco novo.
-- =====================================================================


BEGIN;

CREATE TEMP TABLE resultado_teste (
    id        SERIAL,
    teste     TEXT,
    esperado  TEXT,
    obtido    TEXT,
    passou    BOOLEAN
);

-- Executa um comando que DEVE falhar. Passa se o erro citar o nome esperado
-- (nome da constraint, ou trecho da mensagem quando for erro de trigger).
CREATE PROCEDURE pg_temp.deve_falhar(p_teste TEXT, p_sql TEXT, p_esperado TEXT)
LANGUAGE plpgsql AS $$
DECLARE
    v_constraint TEXT;
    v_mensagem   TEXT;
BEGIN
    BEGIN
        EXECUTE p_sql;
        -- se chegou aqui, o banco aceitou o comando: força erro para desfazer
        RAISE EXCEPTION USING ERRCODE = 'TT001', MESSAGE = 'comando foi aceito';
    EXCEPTION
        WHEN SQLSTATE 'TT001' THEN
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, p_esperado, 'NENHUM ERRO (comando aceito)', FALSE);
            RETURN;
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME, v_mensagem = MESSAGE_TEXT;
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, p_esperado, COALESCE(NULLIF(v_constraint, ''), v_mensagem),
                    COALESCE(v_constraint, '') = p_esperado OR v_mensagem ILIKE '%' || p_esperado || '%');
    END;
END $$;

-- Executa um comando que DEVE ser aceito (e depois desfaz).
CREATE PROCEDURE pg_temp.deve_aceitar(p_teste TEXT, p_sql TEXT)
LANGUAGE plpgsql AS $$
DECLARE
    v_mensagem TEXT;
BEGIN
    BEGIN
        EXECUTE p_sql;
        RAISE EXCEPTION USING ERRCODE = 'TT002', MESSAGE = 'ok';
    EXCEPTION
        WHEN SQLSTATE 'TT002' THEN
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, 'aceitar', 'aceito', TRUE);
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS v_mensagem = MESSAGE_TEXT;
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, 'aceitar', v_mensagem, FALSE);
    END;
END $$;


-- Executa um preparo (setup) e confere o valor devolvido por uma consulta.
-- Tudo é desfeito no final, então um teste não atrapalha o seguinte.
CREATE PROCEDURE pg_temp.deve_ser(p_teste TEXT, p_setup TEXT, p_consulta TEXT, p_esperado TEXT)
LANGUAGE plpgsql AS $$
DECLARE
    v_valor    TEXT;
    v_mensagem TEXT;
BEGIN
    BEGIN
        IF p_setup IS NOT NULL THEN EXECUTE p_setup; END IF;
        EXECUTE p_consulta INTO v_valor;
        RAISE EXCEPTION USING ERRCODE = 'TT003', MESSAGE = 'consulta executada';
    EXCEPTION
        WHEN SQLSTATE 'TT003' THEN
            -- v_valor continua preenchido depois do desfazer (só o banco é revertido)
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, p_esperado, COALESCE(v_valor, 'NULL'), COALESCE(v_valor, 'NULL') = p_esperado);
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS v_mensagem = MESSAGE_TEXT;
            INSERT INTO resultado_teste (teste, esperado, obtido, passou)
            VALUES (p_teste, p_esperado, 'ERRO: ' || v_mensagem, FALSE);
    END;
END $$;

-- ---------------------------------------------------------------------
-- FUNCTIONS
-- ---------------------------------------------------------------------
CALL pg_temp.deve_ser('fn_percentual_progresso: matrícula concluída = 100',
 NULL, $q$SELECT fn_percentual_progresso(1)::text$q$, '100.00');
CALL pg_temp.deve_ser('fn_percentual_progresso: 3 de 6 aulas = 50',
 NULL, $q$SELECT fn_percentual_progresso(3)::text$q$, '50.00');
CALL pg_temp.deve_ser('fn_percentual_progresso: 1 de 6 aulas = 16,67',
 NULL, $q$SELECT fn_percentual_progresso(9)::text$q$, '16.67');
CALL pg_temp.deve_ser('fn_percentual_progresso: matrícula sem progresso = 0',
 NULL, $q$SELECT fn_percentual_progresso(5)::text$q$, '0.00');
CALL pg_temp.deve_ser('fn_percentual_progresso: matrícula inexistente = NULL',
 NULL, $q$SELECT fn_percentual_progresso(999)::text$q$, 'NULL');

CALL pg_temp.deve_ser('fn_matricula_apta_certificado: concluída com notas = verdadeiro',
 NULL, $q$SELECT fn_matricula_apta_certificado(1)::text$q$, 'true');
CALL pg_temp.deve_ser('fn_matricula_apta_certificado: curso sem questionário, 100% das aulas = verdadeiro',
 NULL, $q$SELECT fn_matricula_apta_certificado(8)::text$q$, 'true');
CALL pg_temp.deve_ser('fn_matricula_apta_certificado: só 50% das aulas = falso',
 NULL, $q$SELECT fn_matricula_apta_certificado(3)::text$q$, 'false');
CALL pg_temp.deve_ser('fn_matricula_apta_certificado: 100% das aulas, questionário 2 sem tentativa = falso',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3,4),(3,5),(3,6)$q$,
 $q$SELECT fn_matricula_apta_certificado(3)::text$q$, 'false');
CALL pg_temp.deve_ser('fn_matricula_apta_certificado: nota 6,50 abaixo do mínimo 7,00 = falso',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3,4),(3,5),(3,6);
    INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 6.50)$q$,
 $q$SELECT fn_matricula_apta_certificado(3)::text$q$, 'false');
CALL pg_temp.deve_ser('fn_matricula_apta_certificado: nota exatamente no mínimo (7,00) = verdadeiro',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3,4),(3,5),(3,6);
    INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 7.00)$q$,
 $q$SELECT fn_matricula_apta_certificado(3)::text$q$, 'true');
CALL pg_temp.deve_ser('fn_matricula_apta_certificado: vale a MELHOR tentativa (5,00 e depois 8,00)',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3,4),(3,5),(3,6);
    INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 5.00), (3, 2, 8.00)$q$,
 $q$SELECT fn_matricula_apta_certificado(3)::text$q$, 'true');
CALL pg_temp.deve_ser('fn_matricula_apta_certificado: matrícula inexistente = falso',
 NULL, $q$SELECT fn_matricula_apta_certificado(999)::text$q$, 'false');

CALL pg_temp.deve_ser('fn_validar_certificado: código existente devolve 1 linha',
 NULL, $q$SELECT COUNT(*)::text FROM fn_validar_certificado((SELECT codigo_verificacao FROM certificado WHERE id_matricula = 1))$q$, '1');
CALL pg_temp.deve_ser('fn_validar_certificado: código desconhecido devolve 0 linhas',
 NULL, $q$SELECT COUNT(*)::text FROM fn_validar_certificado('00000000-0000-0000-0000-000000000000')$q$, '0');

-- ---------------------------------------------------------------------
-- TRIGGERS — MATRÍCULA (INSERT)
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('RN-03 Matrícula em curso em rascunho',
 $q$INSERT INTO matricula (id_aluno, id_curso) VALUES (5, 4)$q$, 'RN-03');
CALL pg_temp.deve_falhar('RN-03 Matrícula em curso arquivado',
 $q$INSERT INTO matricula (id_aluno, id_curso) VALUES (5, 5)$q$, 'RN-03');
CALL pg_temp.deve_ser('RN-06 Curso gratuito nasce ATIVA',
 $q$INSERT INTO matricula (id_aluno, id_curso) VALUES (8, 2)$q$,
 $q$SELECT status FROM matricula WHERE id_aluno = 8 AND id_curso = 2$q$, 'ATIVA');
CALL pg_temp.deve_ser('RN-06 Curso pago nasce PENDENTE',
 $q$INSERT INTO matricula (id_aluno, id_curso) VALUES (8, 1)$q$,
 $q$SELECT status FROM matricula WHERE id_aluno = 8 AND id_curso = 1$q$, 'PENDENTE');
CALL pg_temp.deve_falhar('RN-06 Curso pago não pode nascer ATIVA',
 $q$INSERT INTO matricula (id_aluno, id_curso, status) VALUES (8, 1, 'ATIVA')$q$, 'RN-06');
CALL pg_temp.deve_falhar('Matrícula não pode nascer CONCLUIDA',
 $q$INSERT INTO matricula (id_aluno, id_curso, status) VALUES (8, 2, 'CONCLUIDA')$q$, 'RN-06');
CALL pg_temp.deve_falhar('RN-16 Curso pago exige CPF do aluno',
 $q$INSERT INTO matricula (id_aluno, id_curso) VALUES (7, 1)$q$, 'RN-16');
CALL pg_temp.deve_aceitar('RN-16 Aluno sem CPF pode fazer curso gratuito (Helena, após cancelar a matrícula anterior)',
 $q$UPDATE matricula SET status = 'CANCELADA' WHERE id_matricula = 6;
    INSERT INTO matricula (id_aluno, id_curso) VALUES (9, 2)$q$);

-- ---------------------------------------------------------------------
-- TRIGGERS — MATRÍCULA (UPDATE)
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('RN-06 Ativar matrícula de curso pago sem pagamento aprovado',
 $q$UPDATE matricula SET status = 'ATIVA' WHERE id_matricula = 5$q$, 'RN-06');
CALL pg_temp.deve_falhar('RN-10 Concluir matrícula que não está apta',
 $q$UPDATE matricula SET status = 'CONCLUIDA' WHERE id_matricula = 3$q$, 'RN-10');
CALL pg_temp.deve_falhar('RN-05 CONCLUIDA é status final',
 $q$UPDATE matricula SET status = 'ATIVA', data_conclusao = NULL WHERE id_matricula = 1$q$, 'RN-05');
CALL pg_temp.deve_falhar('RN-05 CANCELADA é status final',
 $q$UPDATE matricula SET status = 'ATIVA' WHERE id_matricula = 7$q$, 'RN-05');
CALL pg_temp.deve_falhar('RN-05 ATIVA não volta para PENDENTE',
 $q$UPDATE matricula SET status = 'PENDENTE' WHERE id_matricula = 3$q$, 'RN-05');
CALL pg_temp.deve_falhar('RN-05 PENDENTE não vai direto para CONCLUIDA',
 $q$UPDATE matricula SET status = 'CONCLUIDA', data_conclusao = now() WHERE id_matricula = 5$q$, 'RN-05');
CALL pg_temp.deve_falhar('Trocar o curso de uma matrícula',
 $q$UPDATE matricula SET id_curso = 2 WHERE id_matricula = 3$q$, 'não podem ser alterados');
CALL pg_temp.deve_aceitar('RN-10 Concluir matrícula apta',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3,4),(3,5),(3,6);
    INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 8.00);
    UPDATE matricula SET status = 'CONCLUIDA' WHERE id_matricula = 3$q$);
CALL pg_temp.deve_ser('Conclusão preenche data_conclusao quando não informada',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3,4),(3,5),(3,6);
    INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 8.00);
    UPDATE matricula SET status = 'CONCLUIDA' WHERE id_matricula = 3$q$,
 $q$SELECT (data_conclusao IS NOT NULL)::text FROM matricula WHERE id_matricula = 3$q$, 'true');

-- ---------------------------------------------------------------------
-- TRIGGERS — PAGAMENTO
-- ---------------------------------------------------------------------
CALL pg_temp.deve_ser('RN-06 Pagamento aprovado ativa a matrícula pendente',
 $q$UPDATE pagamento SET status = 'APROVADO', data_confirmacao = now() WHERE id_pagamento = 4$q$,
 $q$SELECT status FROM matricula WHERE id_matricula = 5$q$, 'ATIVA');
CALL pg_temp.deve_ser('Pagamento recusado não ativa a matrícula',
 $q$UPDATE pagamento SET status = 'RECUSADO' WHERE id_pagamento = 4$q$,
 $q$SELECT status FROM matricula WHERE id_matricula = 5$q$, 'PENDENTE');
CALL pg_temp.deve_ser('Pagamento aprovado não reativa matrícula cancelada',
 $q$INSERT INTO pagamento (id_matricula, valor, forma_pagamento, status, data_confirmacao)
    VALUES (7, 49.90, 'PIX', 'APROVADO', now())$q$,
 $q$SELECT status FROM matricula WHERE id_matricula = 7$q$, 'CANCELADA');

-- ---------------------------------------------------------------------
-- TRIGGERS — PROGRESSO / TENTATIVA / AVALIAÇÃO / CERTIFICADO / CURSO
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('RN-08 Progresso em aula de outro curso',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3, 7)$q$, 'RN-08');
CALL pg_temp.deve_falhar('RN-08 Progresso em matrícula PENDENTE',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (5, 11)$q$, 'RN-08');
CALL pg_temp.deve_falhar('RN-08 Progresso em matrícula CANCELADA',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (7, 11)$q$, 'RN-08');
CALL pg_temp.deve_aceitar('RN-08 Progresso válido (matrícula ativa, aula do curso)',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3, 4)$q$);

CALL pg_temp.deve_falhar('RN-08 Tentativa em questionário de outro curso',
 $q$INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 3, 5)$q$, 'RN-08');
CALL pg_temp.deve_falhar('RN-08 Tentativa em matrícula CONCLUIDA',
 $q$INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (4, 3, 5)$q$, 'RN-08');
CALL pg_temp.deve_aceitar('RN-08 Tentativa válida',
 $q$INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 7.5)$q$);

CALL pg_temp.deve_falhar('RN-12 Avaliação de matrícula PENDENTE',
 $q$INSERT INTO avaliacao_curso (id_matricula, nota) VALUES (5, 5)$q$, 'RN-12');
CALL pg_temp.deve_falhar('RN-12 Avaliação de matrícula CANCELADA',
 $q$INSERT INTO avaliacao_curso (id_matricula, nota) VALUES (7, 5)$q$, 'RN-12');
CALL pg_temp.deve_aceitar('RN-12 Avaliação de matrícula ATIVA',
 $q$INSERT INTO avaliacao_curso (id_matricula, nota) VALUES (3, 4)$q$);

CALL pg_temp.deve_falhar('RN-10 Certificado para matrícula que não está CONCLUIDA',
 $q$INSERT INTO certificado (id_matricula) VALUES (3)$q$, 'RN-10');
CALL pg_temp.deve_aceitar('RN-10 Certificado para matrícula CONCLUIDA',
 $q$DELETE FROM certificado WHERE id_matricula = 4; INSERT INTO certificado (id_matricula) VALUES (4)$q$);

CALL pg_temp.deve_falhar('RF-06 Publicar curso sem nenhuma aula',
 $q$INSERT INTO curso (id_instrutor, id_categoria, titulo, descricao, carga_horaria, nivel)
    VALUES (2, 1, 'Curso vazio', 'sem conteúdo', 1, 'INICIANTE');
    UPDATE curso SET status = 'PUBLICADO' WHERE titulo = 'Curso vazio'$q$, 'RF-06');
CALL pg_temp.deve_ser('RF-06 Publicar curso com aulas preenche data_publicacao',
 $q$UPDATE curso SET status = 'PUBLICADO' WHERE id_curso = 4$q$,
 $q$SELECT (status = 'PUBLICADO' AND data_publicacao IS NOT NULL)::text FROM curso WHERE id_curso = 4$q$, 'true');

-- ---------------------------------------------------------------------
-- PROCEDURES
-- ---------------------------------------------------------------------
CALL pg_temp.deve_ser('sp_matricular_aluno: curso pago cria matrícula PENDENTE + pagamento PENDENTE com o preço atual',
 $q$CALL sp_matricular_aluno(8, 1, 'PIX', NULL)$q$,
 $q$SELECT m.status || '/' || p.status || '/' || p.valor FROM matricula m JOIN pagamento p USING (id_matricula) WHERE m.id_aluno = 8 AND m.id_curso = 1$q$,
 'PENDENTE/PENDENTE/99.90');
CALL pg_temp.deve_ser('sp_matricular_aluno: curso gratuito cria matrícula ATIVA e nenhum pagamento',
 $q$CALL sp_matricular_aluno(8, 2, NULL, NULL)$q$,
 $q$SELECT m.status || '/' || (SELECT COUNT(*) FROM pagamento p WHERE p.id_matricula = m.id_matricula) FROM matricula m WHERE m.id_aluno = 8 AND m.id_curso = 2$q$,
 'ATIVA/0');
CALL pg_temp.deve_falhar('sp_matricular_aluno: curso pago sem forma de pagamento',
 $q$CALL sp_matricular_aluno(8, 1, NULL, NULL)$q$, 'forma de pagamento');
CALL pg_temp.deve_falhar('sp_matricular_aluno: curso em rascunho',
 $q$CALL sp_matricular_aluno(8, 4, 'PIX', NULL)$q$, 'RN-03');
CALL pg_temp.deve_falhar('sp_matricular_aluno: curso pago para aluno sem CPF',
 $q$CALL sp_matricular_aluno(7, 1, 'PIX', NULL)$q$, 'RN-16');
CALL pg_temp.deve_falhar('sp_matricular_aluno: forma de pagamento inválida recusada pelo CHECK',
 $q$CALL sp_matricular_aluno(8, 1, 'CHEQUE', NULL)$q$, 'ck_pagamento_forma');
CALL pg_temp.deve_ser('sp_matricular_aluno: se o pagamento falha, a matrícula também não é gravada (atomicidade)',
 $q$DO $d$ DECLARE v INTEGER; BEGIN CALL sp_matricular_aluno(8, 1, 'CHEQUE', v); EXCEPTION WHEN OTHERS THEN NULL; END $d$$q$,
 $q$SELECT COUNT(*)::text FROM matricula WHERE id_aluno = 8 AND id_curso = 1$q$, '0');

CALL pg_temp.deve_ser('sp_confirmar_pagamento: aprovar ativa a matrícula',
 $q$CALL sp_confirmar_pagamento(4, TRUE)$q$,
 $q$SELECT m.status || '/' || (p.data_confirmacao IS NOT NULL) FROM matricula m JOIN pagamento p USING (id_matricula) WHERE p.id_pagamento = 4$q$,
 'ATIVA/true');
CALL pg_temp.deve_ser('sp_confirmar_pagamento: recusar mantém a matrícula PENDENTE',
 $q$CALL sp_confirmar_pagamento(4, FALSE)$q$,
 $q$SELECT m.status || '/' || p.status FROM matricula m JOIN pagamento p USING (id_matricula) WHERE p.id_pagamento = 4$q$,
 'PENDENTE/RECUSADO');
CALL pg_temp.deve_falhar('sp_confirmar_pagamento: pagamento já processado',
 $q$CALL sp_confirmar_pagamento(1, TRUE)$q$, 'já foi processado');
CALL pg_temp.deve_falhar('sp_confirmar_pagamento: pagamento inexistente',
 $q$CALL sp_confirmar_pagamento(999, TRUE)$q$, 'não existe');

CALL pg_temp.deve_ser('sp_cancelar_matricula: cancela matrícula pendente',
 $q$CALL sp_cancelar_matricula(5)$q$,
 $q$SELECT status FROM matricula WHERE id_matricula = 5$q$, 'CANCELADA');
CALL pg_temp.deve_falhar('sp_cancelar_matricula: matrícula concluída não cancela',
 $q$CALL sp_cancelar_matricula(1)$q$, 'RN-05');

CALL pg_temp.deve_ser('sp_emitir_certificado: matrícula apta vira CONCLUIDA e recebe certificado',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3,4),(3,5),(3,6);
    INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 8.00);
    CALL sp_emitir_certificado(3, NULL)$q$,
 $q$SELECT m.status || '/' || (m.data_conclusao IS NOT NULL) || '/' || EXISTS (SELECT 1 FROM certificado c WHERE c.id_matricula = m.id_matricula) FROM matricula m WHERE m.id_matricula = 3$q$,
 'CONCLUIDA/true/true');
CALL pg_temp.deve_falhar('sp_emitir_certificado: matrícula que não está apta',
 $q$CALL sp_emitir_certificado(3, NULL)$q$, 'RN-10');
CALL pg_temp.deve_falhar('sp_emitir_certificado: matrícula pendente',
 $q$CALL sp_emitir_certificado(5, NULL)$q$, 'RN-10');
CALL pg_temp.deve_ser('sp_emitir_certificado: chamar de novo não duplica o certificado',
 $q$CALL sp_emitir_certificado(1, NULL)$q$,
 $q$SELECT COUNT(*)::text FROM certificado WHERE id_matricula = 1$q$, '1');

CALL pg_temp.deve_ser('sp_anonimizar_usuario: remove dados pessoais e desativa a conta',
 $q$CALL sp_anonimizar_usuario(5)$q$,
 $q$SELECT (nome LIKE 'Usuário anonimizado%') || '/' || (cpf IS NULL) || '/' || (telefone IS NULL) || '/' || (NOT ativo) || '/' || (senha_hash = crypt('Senha@123', senha_hash)) FROM usuario WHERE id_usuario = 5$q$,
 'true/true/true/true/false');
CALL pg_temp.deve_ser('sp_anonimizar_usuario: mantém só o ano de nascimento e limpa a escolaridade',
 $q$CALL sp_anonimizar_usuario(5)$q$,
 $q$SELECT data_nascimento || '/' || COALESCE(escolaridade, 'NULL') FROM aluno WHERE id_usuario = 5$q$, '1998-01-01/NULL');
CALL pg_temp.deve_ser('sp_anonimizar_usuario: cancela matrículas em andamento e preserva a concluída e o certificado',
 $q$CALL sp_anonimizar_usuario(5)$q$,
 $q$SELECT (SELECT status FROM matricula WHERE id_matricula = 1) || '/' || (SELECT status FROM matricula WHERE id_matricula = 2) || '/' || (SELECT COUNT(*) FROM certificado WHERE id_matricula = 1)$q$,
 'CONCLUIDA/CANCELADA/1');
CALL pg_temp.deve_falhar('sp_anonimizar_usuario: administrador não é anonimizado',
 $q$CALL sp_anonimizar_usuario(1)$q$, 'administrador');

-- ---------------------------------------------------------------------
-- VIEWS
-- ---------------------------------------------------------------------
CALL pg_temp.deve_ser('vw_catalogo_cursos: só cursos PUBLICADOS (1, 2 e 3)',
 NULL, $q$SELECT string_agg(id_curso::text, ',' ORDER BY id_curso) FROM vw_catalogo_cursos$q$, '1,2,3');
CALL pg_temp.deve_ser('vw_catalogo_cursos: curso 1 tem 6 aulas, 112 min e média 5,00',
 NULL, $q$SELECT qtd_aulas || '/' || minutos_conteudo || '/' || media_avaliacoes FROM vw_catalogo_cursos WHERE id_curso = 1$q$, '6/112/5.00');
CALL pg_temp.deve_ser('vw_progresso_matricula: só matrículas ATIVA e CONCLUIDA',
 NULL, $q$SELECT COUNT(*)::text FROM vw_progresso_matricula$q$, '8');
CALL pg_temp.deve_ser('vw_progresso_matricula: Ana no SQL tem 100%',
 NULL, $q$SELECT percentual::text FROM vw_progresso_matricula WHERE id_matricula = 1$q$, '100.00');
CALL pg_temp.deve_ser('vw_progresso_matricula: percentual igual ao de fn_percentual_progresso em todas as matrículas',
 NULL, $q$SELECT COUNT(*)::text FROM vw_progresso_matricula v WHERE v.percentual <> fn_percentual_progresso(v.id_matricula)$q$, '0');
CALL pg_temp.deve_ser('vw_progresso_matricula: pronta_para_certificado igual à regra de fn_matricula_apta_certificado',
 NULL, $q$SELECT COUNT(*)::text FROM vw_progresso_matricula v
          WHERE v.pronta_para_certificado <> (v.status = 'ATIVA' AND fn_matricula_apta_certificado(v.id_matricula))$q$, '0');
CALL pg_temp.deve_ser('vw_progresso_matricula: matrícula ativa com tudo cumprido aparece como pronta para certificado',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3,4),(3,5),(3,6);
    INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 8.00)$q$,
 $q$SELECT pronta_para_certificado::text FROM vw_progresso_matricula WHERE id_matricula = 3$q$, 'true');
CALL pg_temp.deve_ser('vw_certificados_emitidos: 3 certificados',
 NULL, $q$SELECT COUNT(*)::text FROM vw_certificados_emitidos$q$, '3');
CALL pg_temp.deve_ser('vw_faturamento_mensal: outubro/2026 = 5 pagamentos, 399,50',
 NULL, $q$SELECT pagamentos || '/' || faturamento FROM vw_faturamento_mensal WHERE mes = DATE '2026-10-01'$q$, '5/399.50');
CALL pg_temp.deve_ser('vw_faturamento_mensal: novembro/2026 = 1 pagamento, 29,90',
 NULL, $q$SELECT pagamentos || '/' || faturamento FROM vw_faturamento_mensal WHERE mes = DATE '2026-11-01'$q$, '1/29.90');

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
