-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 06_triggers.sql
-- Triggers: regras de negócio que olham outras tabelas ou o status
-- anterior da linha, o que uma constraint sozinha não consegue (Entrega 5).
-- Executar depois do script 04 (usam as funções fn_*).
--
-- Padrão dos nomes: função tg_<assunto>() e trigger tg_<assunto>.
-- Padrão das mensagens: "RN-xx: explicação", para o teste e o usuário
-- saberem qual regra foi violada.
-- Quando a linha referencia algo que não existe (aula, matrícula...), o
-- trigger deixa passar de propósito: quem recusa é a chave estrangeira,
-- com o erro correto.
-- =====================================================================

-- ---------------------------------------------------------------------
-- MATRICULA — INSERT: curso publicado (RN-03), CPF (RN-16) e status inicial (RN-06)
-- ---------------------------------------------------------------------
-- [inicio: tg_matricula_inserir]
CREATE OR REPLACE FUNCTION tg_matricula_inserir()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_status_curso VARCHAR;
    v_preco        NUMERIC(10,2);
    v_cpf          CHAR(11);
    v_inicial      VARCHAR;
BEGIN
    SELECT status, preco INTO v_status_curso, v_preco FROM curso WHERE id_curso = NEW.id_curso;
    IF NOT FOUND THEN
        RETURN NEW;                       -- a FK recusa curso inexistente
    END IF;

    IF v_status_curso <> 'PUBLICADO' THEN
        RAISE EXCEPTION 'RN-03: o curso % está % e não aceita novas matrículas', NEW.id_curso, v_status_curso
            USING ERRCODE = 'check_violation';
    END IF;

    -- RN-06: gratuito já nasce ATIVA; pago nasce PENDENTE até o pagamento ser aprovado
    v_inicial := CASE WHEN v_preco = 0 THEN 'ATIVA' ELSE 'PENDENTE' END;
    IF NEW.status NOT IN ('PENDENTE', v_inicial) THEN
        RAISE EXCEPTION 'RN-06: matrícula nova neste curso começa % (não pode ser criada como %)', v_inicial, NEW.status
            USING ERRCODE = 'check_violation';
    END IF;

    -- RN-16: curso pago exige CPF do aluno (necessário para a cobrança)
    IF v_preco > 0 THEN
        SELECT cpf INTO v_cpf FROM usuario WHERE id_usuario = NEW.id_aluno;
        IF FOUND AND v_cpf IS NULL THEN
            RAISE EXCEPTION 'RN-16: curso pago exige CPF cadastrado (aluno %)', NEW.id_aluno
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;

    NEW.status := v_inicial;
    RETURN NEW;
END;
$$;
-- [fim: tg_matricula_inserir]

CREATE TRIGGER tg_matricula_inserir
BEFORE INSERT ON matricula
FOR EACH ROW EXECUTE FUNCTION tg_matricula_inserir();

-- ---------------------------------------------------------------------
-- MATRICULA — UPDATE: transições de status permitidas (RN-05, RN-06, RN-10)
-- ---------------------------------------------------------------------
-- [inicio: tg_matricula_atualizar]
CREATE OR REPLACE FUNCTION tg_matricula_atualizar()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_preco NUMERIC(10,2);
BEGIN
    IF NEW.id_aluno <> OLD.id_aluno OR NEW.id_curso <> OLD.id_curso THEN
        RAISE EXCEPTION 'Matrícula %: aluno e curso não podem ser alterados (crie outra matrícula)', OLD.id_matricula
            USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.status = OLD.status THEN
        RETURN NEW;                       -- não mudou de status: nada a conferir aqui
    END IF;
    IF NEW.status NOT IN ('PENDENTE', 'ATIVA', 'CONCLUIDA', 'CANCELADA') THEN
        RETURN NEW;                       -- status inválido: quem recusa é o CHECK
    END IF;

    IF OLD.status IN ('CONCLUIDA', 'CANCELADA') THEN
        RAISE EXCEPTION 'RN-05: matrícula % está % e esse status é final', OLD.id_matricula, OLD.status
            USING ERRCODE = 'check_violation';
    END IF;

    IF OLD.status = 'PENDENTE' AND NEW.status = 'ATIVA' THEN
        SELECT preco INTO v_preco FROM curso WHERE id_curso = OLD.id_curso;
        IF v_preco > 0 AND NOT EXISTS (SELECT 1 FROM pagamento
                                        WHERE id_matricula = OLD.id_matricula AND status = 'APROVADO') THEN
            RAISE EXCEPTION 'RN-06: curso pago só ativa a matrícula % depois de um pagamento aprovado', OLD.id_matricula
                USING ERRCODE = 'check_violation';
        END IF;

    ELSIF OLD.status IN ('PENDENTE', 'ATIVA') AND NEW.status = 'CANCELADA' THEN
        NULL;                             -- cancelar é sempre permitido enquanto não concluiu

    ELSIF OLD.status = 'ATIVA' AND NEW.status = 'CONCLUIDA' THEN
        IF NOT fn_matricula_apta_certificado(OLD.id_matricula) THEN
            RAISE EXCEPTION 'RN-10: matrícula % não está apta (faltam aulas ou nota mínima em questionário)', OLD.id_matricula
                USING ERRCODE = 'check_violation';
        END IF;
        NEW.data_conclusao := COALESCE(NEW.data_conclusao, now());

    ELSE
        RAISE EXCEPTION 'RN-05: transição de % para % não é permitida', OLD.status, NEW.status
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;
-- [fim: tg_matricula_atualizar]

CREATE TRIGGER tg_matricula_atualizar
BEFORE UPDATE ON matricula
FOR EACH ROW EXECUTE FUNCTION tg_matricula_atualizar();

-- ---------------------------------------------------------------------
-- PAGAMENTO — aprovado ativa a matrícula pendente (RN-06)
-- AFTER: o CHECK da própria linha (ex.: data_confirmacao) já foi avaliado.
-- ---------------------------------------------------------------------
-- [inicio: tg_pagamento_aprovado]
CREATE OR REPLACE FUNCTION tg_pagamento_aprovado()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE matricula
       SET status = 'ATIVA'
     WHERE id_matricula = NEW.id_matricula
       AND status = 'PENDENTE';           -- matrícula cancelada não é reativada
    RETURN NULL;
END;
$$;
-- [fim: tg_pagamento_aprovado]

CREATE TRIGGER tg_pagamento_aprovado
AFTER INSERT OR UPDATE OF status ON pagamento
FOR EACH ROW WHEN (NEW.status = 'APROVADO')
EXECUTE FUNCTION tg_pagamento_aprovado();

-- ---------------------------------------------------------------------
-- PROGRESSO_AULA — aula do curso da matrícula e matrícula ativa (RN-08)
-- ---------------------------------------------------------------------
-- [inicio: tg_progresso_validar]
CREATE OR REPLACE FUNCTION tg_progresso_validar()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_curso_matricula INTEGER;
    v_status          VARCHAR;
    v_curso_aula      INTEGER;
BEGIN
    SELECT id_curso, status INTO v_curso_matricula, v_status
      FROM matricula WHERE id_matricula = NEW.id_matricula;
    IF NOT FOUND THEN
        RETURN NEW;                       -- a FK recusa
    END IF;

    SELECT m.id_curso INTO v_curso_aula
      FROM aula a JOIN modulo m ON m.id_modulo = a.id_modulo
     WHERE a.id_aula = NEW.id_aula;
    IF NOT FOUND THEN
        RETURN NEW;                       -- a FK recusa
    END IF;

    IF v_curso_aula <> v_curso_matricula THEN
        RAISE EXCEPTION 'RN-08: a aula % não pertence ao curso da matrícula %', NEW.id_aula, NEW.id_matricula
            USING ERRCODE = 'check_violation';
    END IF;
    IF v_status <> 'ATIVA' THEN
        RAISE EXCEPTION 'RN-08: a matrícula % está % e só matrícula ATIVA registra progresso', NEW.id_matricula, v_status
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;
-- [fim: tg_progresso_validar]

CREATE TRIGGER tg_progresso_validar
BEFORE INSERT OR UPDATE ON progresso_aula
FOR EACH ROW EXECUTE FUNCTION tg_progresso_validar();

-- ---------------------------------------------------------------------
-- TENTATIVA_QUESTIONARIO — mesma validação do progresso (RN-08)
-- ---------------------------------------------------------------------
-- [inicio: tg_tentativa_validar]
CREATE OR REPLACE FUNCTION tg_tentativa_validar()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_curso_matricula  INTEGER;
    v_status           VARCHAR;
    v_curso_questionario INTEGER;
BEGIN
    SELECT id_curso, status INTO v_curso_matricula, v_status
      FROM matricula WHERE id_matricula = NEW.id_matricula;
    IF NOT FOUND THEN
        RETURN NEW;
    END IF;

    SELECT m.id_curso INTO v_curso_questionario
      FROM questionario q JOIN modulo m ON m.id_modulo = q.id_modulo
     WHERE q.id_questionario = NEW.id_questionario;
    IF NOT FOUND THEN
        RETURN NEW;
    END IF;

    IF v_curso_questionario <> v_curso_matricula THEN
        RAISE EXCEPTION 'RN-08: o questionário % não pertence ao curso da matrícula %', NEW.id_questionario, NEW.id_matricula
            USING ERRCODE = 'check_violation';
    END IF;
    IF v_status <> 'ATIVA' THEN
        RAISE EXCEPTION 'RN-08: a matrícula % está % e só matrícula ATIVA faz tentativas', NEW.id_matricula, v_status
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;
-- [fim: tg_tentativa_validar]

CREATE TRIGGER tg_tentativa_validar
BEFORE INSERT OR UPDATE ON tentativa_questionario
FOR EACH ROW EXECUTE FUNCTION tg_tentativa_validar();

-- ---------------------------------------------------------------------
-- AVALIACAO_CURSO — só matrícula ATIVA ou CONCLUIDA avalia (RN-12)
-- ---------------------------------------------------------------------
-- [inicio: tg_avaliacao_validar]
CREATE OR REPLACE FUNCTION tg_avaliacao_validar()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_status VARCHAR;
BEGIN
    SELECT status INTO v_status FROM matricula WHERE id_matricula = NEW.id_matricula;
    IF FOUND AND v_status NOT IN ('ATIVA', 'CONCLUIDA') THEN
        RAISE EXCEPTION 'RN-12: a matrícula % está % e não pode avaliar o curso', NEW.id_matricula, v_status
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;
-- [fim: tg_avaliacao_validar]

CREATE TRIGGER tg_avaliacao_validar
BEFORE INSERT ON avaliacao_curso
FOR EACH ROW EXECUTE FUNCTION tg_avaliacao_validar();

-- ---------------------------------------------------------------------
-- CERTIFICADO — só para matrícula CONCLUIDA (RN-10)
-- A conclusão já exigiu 100% das aulas e as notas (trigger da matrícula);
-- por isso aqui basta conferir o status. Se o instrutor acrescentar uma
-- aula depois, quem já concluiu não perde o direito ao certificado.
-- ---------------------------------------------------------------------
-- [inicio: tg_certificado_validar]
CREATE OR REPLACE FUNCTION tg_certificado_validar()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_status VARCHAR;
BEGIN
    SELECT status INTO v_status FROM matricula WHERE id_matricula = NEW.id_matricula;
    IF FOUND AND v_status <> 'CONCLUIDA' THEN
        RAISE EXCEPTION 'RN-10: a matrícula % está % e só matrícula CONCLUIDA recebe certificado', NEW.id_matricula, v_status
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;
-- [fim: tg_certificado_validar]

CREATE TRIGGER tg_certificado_validar
BEFORE INSERT ON certificado
FOR EACH ROW EXECUTE FUNCTION tg_certificado_validar();

-- ---------------------------------------------------------------------
-- CURSO — publicação exige conteúdo e preenche a data (RF-06)
-- ---------------------------------------------------------------------
-- [inicio: tg_curso_publicar]
CREATE OR REPLACE FUNCTION tg_curso_publicar()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status <> 'PUBLICADO' THEN
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.status = 'PUBLICADO' THEN
        RETURN NEW;                       -- já estava publicado: só confere na hora de publicar
    END IF;

    IF fn_total_aulas_curso(NEW.id_curso) = 0 THEN
        RAISE EXCEPTION 'RF-06: o curso % não tem nenhuma aula e não pode ser publicado', NEW.id_curso
            USING ERRCODE = 'check_violation';
    END IF;

    NEW.data_publicacao := COALESCE(NEW.data_publicacao, now());
    RETURN NEW;
END;
$$;
-- [fim: tg_curso_publicar]

CREATE TRIGGER tg_curso_publicar
BEFORE INSERT OR UPDATE ON curso
FOR EACH ROW EXECUTE FUNCTION tg_curso_publicar();
