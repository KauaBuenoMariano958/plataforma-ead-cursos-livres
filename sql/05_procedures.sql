-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 05_procedures.sql
-- Procedures: operações com vários passos, executadas com CALL (Entrega 5).
-- Executar depois do script 04. Cada CALL é atômico: se qualquer passo
-- falhar, nada do que a procedure fez é gravado.
--
-- sp_cancelar_matricula e sp_anonimizar_usuario são SECURITY DEFINER:
-- rodam com as permissões do dono, para o perfil de suporte (Entrega 6)
-- poder executá-las sem ter UPDATE nas tabelas. As demais são usadas pela
-- aplicação, que já tem as permissões necessárias.
-- =====================================================================

-- [inicio: sp_matricular_aluno]
CREATE OR REPLACE PROCEDURE sp_matricular_aluno(
    p_id_aluno         INTEGER,
    p_id_curso         INTEGER,
    p_forma_pagamento  VARCHAR DEFAULT NULL,
    INOUT p_id_matricula INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_preco NUMERIC(10,2);
BEGIN
    -- FOR SHARE: o preço não muda entre a leitura e a gravação do pagamento
    SELECT preco INTO v_preco FROM curso WHERE id_curso = p_id_curso FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Curso % não existe', p_id_curso;
    END IF;

    IF v_preco > 0 AND p_forma_pagamento IS NULL THEN
        RAISE EXCEPTION 'Curso pago: informe a forma de pagamento (PIX, CARTAO ou BOLETO)';
    END IF;

    -- o trigger da matrícula confere RN-03 (curso publicado), RN-16 (CPF)
    -- e define o status inicial (RN-06)
    INSERT INTO matricula (id_aluno, id_curso)
    VALUES (p_id_aluno, p_id_curso)
    RETURNING id_matricula INTO p_id_matricula;

    -- curso pago: registra o pagamento pendente com o preço de HOJE (RN-07)
    IF v_preco > 0 THEN
        INSERT INTO pagamento (id_matricula, valor, forma_pagamento)
        VALUES (p_id_matricula, v_preco, p_forma_pagamento);
    END IF;
END;
$$;
-- [fim: sp_matricular_aluno]

-- [inicio: sp_confirmar_pagamento]
CREATE OR REPLACE PROCEDURE sp_confirmar_pagamento(
    p_id_pagamento  INTEGER,
    p_aprovado      BOOLEAN
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status VARCHAR;
BEGIN
    -- FOR UPDATE: duas confirmações simultâneas do mesmo pagamento não passam juntas
    SELECT status INTO v_status FROM pagamento WHERE id_pagamento = p_id_pagamento FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pagamento % não existe', p_id_pagamento;
    END IF;

    IF v_status <> 'PENDENTE' THEN
        RAISE EXCEPTION 'Pagamento % já foi processado (status %)', p_id_pagamento, v_status;
    END IF;

    UPDATE pagamento
       SET status           = CASE WHEN p_aprovado THEN 'APROVADO' ELSE 'RECUSADO' END,
           data_confirmacao = CASE WHEN p_aprovado THEN now() END
     WHERE id_pagamento = p_id_pagamento;
    -- se foi aprovado, o trigger tg_pagamento_aprovado ativa a matrícula
END;
$$;
-- [fim: sp_confirmar_pagamento]

-- [inicio: sp_cancelar_matricula]
CREATE OR REPLACE PROCEDURE sp_cancelar_matricula(p_id_matricula INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE matricula SET status = 'CANCELADA' WHERE id_matricula = p_id_matricula;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Matrícula % não existe', p_id_matricula;
    END IF;
    -- matrícula CONCLUIDA ou já CANCELADA é recusada pelo trigger (RN-05)
    -- os pagamentos continuam no histórico
END;
$$;
-- [fim: sp_cancelar_matricula]

-- [inicio: sp_emitir_certificado]
CREATE OR REPLACE PROCEDURE sp_emitir_certificado(
    p_id_matricula INTEGER,
    INOUT p_codigo UUID DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status VARCHAR;
BEGIN
    SELECT status INTO v_status FROM matricula WHERE id_matricula = p_id_matricula FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Matrícula % não existe', p_id_matricula;
    END IF;

    IF v_status = 'CONCLUIDA' THEN
        -- já concluída: devolve o certificado que já existe (pode chamar de novo sem efeito colateral)
        SELECT codigo_verificacao INTO p_codigo FROM certificado WHERE id_matricula = p_id_matricula;
        IF FOUND THEN
            RETURN;
        END IF;
    ELSIF v_status <> 'ATIVA' THEN
        RAISE EXCEPTION 'RN-10: matrícula % está %; só matrícula ATIVA pode receber certificado',
                        p_id_matricula, v_status;
    ELSIF NOT fn_matricula_apta_certificado(p_id_matricula) THEN
        RAISE EXCEPTION 'RN-10: matrícula % ainda não cumpriu 100%% das aulas e a nota mínima dos questionários',
                        p_id_matricula;
    ELSE
        -- o trigger preenche data_conclusao e confere a regra mais uma vez
        UPDATE matricula SET status = 'CONCLUIDA' WHERE id_matricula = p_id_matricula;
    END IF;

    INSERT INTO certificado (id_matricula)
    VALUES (p_id_matricula)
    RETURNING codigo_verificacao INTO p_codigo;
END;
$$;
-- [fim: sp_emitir_certificado]

-- [inicio: sp_anonimizar_usuario]
CREATE OR REPLACE PROCEDURE sp_anonimizar_usuario(p_id_usuario INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
    v_admin BOOLEAN;
BEGIN
    SELECT administrador INTO v_admin FROM usuario WHERE id_usuario = p_id_usuario FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Usuário % não existe', p_id_usuario;
    END IF;
    IF v_admin THEN
        RAISE EXCEPTION 'Usuário % é administrador e não pode ser anonimizado por esta procedure', p_id_usuario;
    END IF;

    -- quem sai da plataforma não continua estudando: cancela o que está em andamento
    UPDATE matricula SET status = 'CANCELADA'
     WHERE id_aluno = p_id_usuario AND status IN ('PENDENTE', 'ATIVA');

    -- remove tudo que identifica a pessoa; a linha continua existindo
    -- para não quebrar matrículas, pagamentos e certificados (RN-14)
    UPDATE usuario
       SET nome       = 'Usuário anonimizado #' || id_usuario,
           email      = 'anonimo' || id_usuario || '@anonimizado.invalid',
           cpf        = NULL,
           telefone   = NULL,
           senha_hash = crypt(gen_random_uuid()::TEXT, gen_salt('bf', 8)),  -- senha impossível de adivinhar
           ativo      = FALSE
     WHERE id_usuario = p_id_usuario;

    -- data de nascimento é NOT NULL: mantém só o ano (serve para estatística, não identifica)
    UPDATE aluno
       SET data_nascimento = make_date(EXTRACT(YEAR FROM data_nascimento)::INTEGER, 1, 1),
           escolaridade    = NULL
     WHERE id_usuario = p_id_usuario;

    UPDATE instrutor SET biografia = NULL WHERE id_usuario = p_id_usuario;
END;
$$;
-- [fim: sp_anonimizar_usuario]
