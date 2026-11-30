-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- testes/testes_constraints.sql
-- Testes do modelo físico (Entrega 4): constraints PK, FK, UNIQUE, CHECK.
-- (As regras implementadas por trigger estão em testes_regras.sql.)
--
-- Cada teste TENTA VIOLAR uma regra e confere se o banco recusou com a
-- constraint certa. Nada é gravado: cada tentativa roda dentro de um
-- bloco que é desfeito, e o script inteiro termina com ROLLBACK.
--
-- Executar depois dos scripts 01 a 09:
--   psql -U postgres -d plataforma_ead -f testes/testes_constraints.sql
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

-- ---------------------------------------------------------------------
-- USUARIO
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('RN-13 e-mail duplicado',
 $q$INSERT INTO usuario (nome, email, senha_hash) VALUES ('X', 'ana.souza@email.com', 'h')$q$,
 'uq_usuario_email');

CALL pg_temp.deve_falhar('RN-13 CPF duplicado',
 $q$INSERT INTO usuario (nome, email, cpf, senha_hash) VALUES ('X', 'x@x.com', '55566677788', 'h')$q$,
 'uq_usuario_cpf');

CALL pg_temp.deve_falhar('CPF com pontuação',
 $q$INSERT INTO usuario (nome, email, cpf, senha_hash) VALUES ('X', 'x@x.com', '123.456.789', 'h')$q$,
 'ck_usuario_cpf_digitos');

CALL pg_temp.deve_falhar('Usuário sem nome (NOT NULL)',
 $q$INSERT INTO usuario (email, senha_hash) VALUES ('x@x.com', 'h')$q$,
 'null value in column "nome"');

CALL pg_temp.deve_aceitar('Vários usuários sem CPF (UNIQUE aceita NULL)',
 $q$INSERT INTO usuario (nome, email, senha_hash) VALUES ('X', 'x1@x.com', 'h'), ('Y', 'y1@y.com', 'h')$q$);

CALL pg_temp.deve_falhar('ID gerado pelo banco (IDENTITY ALWAYS)',
 $q$INSERT INTO usuario (id_usuario, nome, email, senha_hash) VALUES (999, 'X', 'x@x.com', 'h')$q$,
 'cannot insert a non-DEFAULT value into column "id_usuario"');

-- ---------------------------------------------------------------------
-- ALUNO / INSTRUTOR
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('Aluno sem usuário correspondente (FK)',
 $q$INSERT INTO aluno (id_usuario, data_nascimento) VALUES (999, '2000-01-01')$q$,
 'fk_aluno_usuario');

CALL pg_temp.deve_falhar('Data de nascimento no futuro',
 $q$UPDATE aluno SET data_nascimento = CURRENT_DATE + 1 WHERE id_usuario = 5$q$,
 'ck_aluno_data_nascimento');

CALL pg_temp.deve_falhar('Escolaridade inválida',
 $q$UPDATE aluno SET escolaridade = 'DOUTORADO' WHERE id_usuario = 5$q$,
 'ck_aluno_escolaridade');

CALL pg_temp.deve_falhar('Apagar usuário com dados de aluno (RESTRICT)',
 $q$DELETE FROM usuario WHERE id_usuario = 5$q$,
 'fk_aluno_usuario');

-- ---------------------------------------------------------------------
-- CATEGORIA / CURSO
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('Categoria com nome repetido',
 $q$INSERT INTO categoria (nome) VALUES ('Programação')$q$,
 'uq_categoria_nome');

CALL pg_temp.deve_falhar('RN-01 Curso com instrutor inexistente',
 $q$INSERT INTO curso (id_instrutor, id_categoria, titulo, descricao, carga_horaria, nivel)
    VALUES (5, 1, 'X', 'X', 1, 'INICIANTE')$q$,
 'fk_curso_instrutor');

CALL pg_temp.deve_falhar('RN-02 Curso sem categoria',
 $q$INSERT INTO curso (id_instrutor, titulo, descricao, carga_horaria, nivel)
    VALUES (2, 'X', 'X', 1, 'INICIANTE')$q$,
 'null value in column "id_categoria"');

CALL pg_temp.deve_falhar('Preço negativo',
 $q$UPDATE curso SET preco = -1 WHERE id_curso = 1$q$,
 'ck_curso_preco');

CALL pg_temp.deve_falhar('Carga horária zero',
 $q$UPDATE curso SET carga_horaria = 0 WHERE id_curso = 1$q$,
 'ck_curso_carga_horaria');

CALL pg_temp.deve_falhar('Nível inválido',
 $q$UPDATE curso SET nivel = 'EXPERT' WHERE id_curso = 1$q$,
 'ck_curso_nivel');

CALL pg_temp.deve_falhar('Status de curso inválido',
 $q$UPDATE curso SET status = 'ATIVO' WHERE id_curso = 1$q$,
 'ck_curso_status');

CALL pg_temp.deve_falhar('Curso publicado sem data de publicação',
 $q$UPDATE curso SET data_publicacao = NULL WHERE id_curso = 1$q$,
 'ck_curso_publicacao');

CALL pg_temp.deve_falhar('Apagar categoria com cursos (RESTRICT)',
 $q$DELETE FROM categoria WHERE id_categoria = 1$q$,
 'fk_curso_categoria');

CALL pg_temp.deve_falhar('RN-14 Apagar curso com matrículas (RESTRICT)',
 $q$DELETE FROM curso WHERE id_curso = 1$q$,
 'fk_matricula_curso');

-- ---------------------------------------------------------------------
-- MÓDULO / AULA / MATERIAL / QUESTIONÁRIO
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('RN-15 Ordem de módulo repetida no curso',
 $q$INSERT INTO modulo (id_curso, titulo, ordem) VALUES (1, 'X', 1)$q$,
 'uq_modulo_curso_ordem');

CALL pg_temp.deve_falhar('RN-15 Ordem de aula repetida no módulo',
 $q$INSERT INTO aula (id_modulo, titulo, tipo, url_conteudo, duracao_minutos, ordem) VALUES (1, 'X', 'VIDEO', 'u', 5, 1)$q$,
 'uq_aula_modulo_ordem');

CALL pg_temp.deve_falhar('Ordem zero',
 $q$INSERT INTO modulo (id_curso, titulo, ordem) VALUES (1, 'X', 0)$q$,
 'ck_modulo_ordem');

CALL pg_temp.deve_falhar('Tipo de aula inválido',
 $q$UPDATE aula SET tipo = 'AUDIO' WHERE id_aula = 1$q$,
 'ck_aula_tipo');

CALL pg_temp.deve_falhar('Duração de aula zero',
 $q$UPDATE aula SET duracao_minutos = 0 WHERE id_aula = 1$q$,
 'ck_aula_duracao');

CALL pg_temp.deve_falhar('Tipo de material inválido',
 $q$UPDATE material SET tipo = 'VIDEO' WHERE id_material = 1$q$,
 'ck_material_tipo');

CALL pg_temp.deve_falhar('Nota mínima acima de 10',
 $q$UPDATE questionario SET nota_minima = 11 WHERE id_questionario = 1$q$,
 'ck_questionario_nota_minima');

CALL pg_temp.deve_aceitar('CASCADE: apagar curso em rascunho sem alunos leva módulos e aulas',
 $q$DELETE FROM curso WHERE id_curso = 4$q$);

CALL pg_temp.deve_falhar('RESTRICT bloqueia a cascata: módulo com aulas já concluídas',
 $q$DELETE FROM modulo WHERE id_modulo = 1$q$,
 'fk_progresso_aula_aula');

-- ---------------------------------------------------------------------
-- MATRÍCULA
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('RN-04 Matrícula duplicada (não cancelada) no mesmo curso',
 $q$INSERT INTO matricula (id_aluno, id_curso) VALUES (5, 2)$q$,
 'ux_matricula_aluno_curso_ativa');

CALL pg_temp.deve_aceitar('D-06 Rematrícula permitida quando a anterior está cancelada',
 $q$UPDATE matricula SET status = 'CANCELADA' WHERE id_matricula = 2;
    INSERT INTO matricula (id_aluno, id_curso, status) VALUES (5, 2, 'ATIVA')$q$);

CALL pg_temp.deve_falhar('Matrícula para usuário que não é aluno (FK)',
 $q$INSERT INTO matricula (id_aluno, id_curso) VALUES (2, 1)$q$,
 'fk_matricula_aluno');

CALL pg_temp.deve_falhar('RN-05 Status de matrícula inválido',
 $q$UPDATE matricula SET status = 'TRANCADA' WHERE id_matricula = 3$q$,
 'ck_matricula_status');

CALL pg_temp.deve_falhar('Matrícula concluída sem data de conclusão',
 $q$UPDATE matricula SET data_conclusao = NULL WHERE id_matricula = 1$q$,
 'ck_matricula_conclusao');

CALL pg_temp.deve_falhar('Data de conclusão em matrícula não concluída',
 $q$UPDATE matricula SET data_conclusao = now() WHERE id_matricula = 3$q$,
 'ck_matricula_conclusao');

-- ---------------------------------------------------------------------
-- PROGRESSO / TENTATIVA
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('Concluir a mesma aula duas vezes (PK composta)',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3, 1)$q$,
 'pk_progresso_aula');

CALL pg_temp.deve_falhar('Progresso em aula inexistente',
 $q$INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3, 999)$q$,
 'fk_progresso_aula_aula');

CALL pg_temp.deve_falhar('Nota de tentativa acima de 10',
 $q$INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 1, 10.5)$q$,
 'ck_tentativa_nota');

-- ---------------------------------------------------------------------
-- PAGAMENTO
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('Pagamento com valor zero',
 $q$INSERT INTO pagamento (id_matricula, valor, forma_pagamento) VALUES (5, 0, 'PIX')$q$,
 'ck_pagamento_valor');

CALL pg_temp.deve_falhar('Forma de pagamento inválida',
 $q$INSERT INTO pagamento (id_matricula, valor, forma_pagamento) VALUES (5, 10, 'CHEQUE')$q$,
 'ck_pagamento_forma');

CALL pg_temp.deve_falhar('Pagamento aprovado sem data de confirmação',
 $q$UPDATE pagamento SET status = 'APROVADO' WHERE id_pagamento = 4$q$,
 'ck_pagamento_confirmacao');

CALL pg_temp.deve_falhar('Apagar matrícula com pagamentos (RESTRICT)',
 $q$DELETE FROM matricula WHERE id_matricula = 5$q$,
 'fk_pagamento_matricula');

-- ---------------------------------------------------------------------
-- CERTIFICADO / AVALIAÇÃO
-- ---------------------------------------------------------------------
CALL pg_temp.deve_falhar('RN-11 Segundo certificado para a mesma matrícula',
 $q$INSERT INTO certificado (id_matricula) VALUES (1)$q$,
 'uq_certificado_matricula');

CALL pg_temp.deve_falhar('RN-11 Código de verificação repetido',
 $q$DELETE FROM certificado WHERE id_matricula = 4;
    INSERT INTO certificado (id_matricula, codigo_verificacao)
    SELECT 4, codigo_verificacao FROM certificado WHERE id_matricula = 1$q$,
 'uq_certificado_codigo');

CALL pg_temp.deve_falhar('RN-12 Segunda avaliação para a mesma matrícula',
 $q$INSERT INTO avaliacao_curso (id_matricula, nota) VALUES (1, 4)$q$,
 'uq_avaliacao_curso_matricula');

CALL pg_temp.deve_falhar('RN-12 Nota de avaliação fora de 1 a 5',
 $q$INSERT INTO avaliacao_curso (id_matricula, nota) VALUES (3, 6)$q$,
 'ck_avaliacao_curso_nota');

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
