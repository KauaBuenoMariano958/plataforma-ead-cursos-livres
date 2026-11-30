-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 04_functions.sql
-- Funções de cálculo e consulta (Entrega 5).
-- Executar depois do script 03 e ANTES dos triggers (06), que usam estas funções.
--
-- SECURITY DEFINER: as funções rodam com as permissões do dono (quem criou
-- o banco), e não de quem chama. Assim o perfil de relatório (Entrega 6)
-- consegue usar as views que chamam estas funções sem ter acesso às
-- tabelas. Todas são só de leitura, e o search_path fixo impede que alguém
-- "troque" uma tabela criando outra com o mesmo nome em outro schema.
--
-- As linhas "-- [inicio: nome]" e "-- [fim: nome]" só marcam onde cada
-- objeto começa e termina; o gerador do PDF usa essas marcas para colocar
-- o script de cada objeto na documentação.
-- =====================================================================

-- [inicio: fn_total_aulas_curso]
CREATE OR REPLACE FUNCTION fn_total_aulas_curso(p_id_curso INTEGER)
RETURNS INTEGER
LANGUAGE sql STABLE
SECURITY DEFINER SET search_path = public, pg_temp
AS $$
    SELECT COUNT(*)::INTEGER
    FROM aula a
    JOIN modulo m ON m.id_modulo = a.id_modulo
    WHERE m.id_curso = p_id_curso;
$$;
-- [fim: fn_total_aulas_curso]

-- [inicio: fn_aulas_concluidas]
CREATE OR REPLACE FUNCTION fn_aulas_concluidas(p_id_matricula INTEGER)
RETURNS INTEGER
LANGUAGE sql STABLE
SECURITY DEFINER SET search_path = public, pg_temp
AS $$
    -- só conta aulas do curso da matrícula (proteção extra além do trigger de progresso)
    SELECT COUNT(*)::INTEGER
    FROM matricula mt
    JOIN modulo m          ON m.id_curso   = mt.id_curso
    JOIN aula a            ON a.id_modulo  = m.id_modulo
    JOIN progresso_aula p  ON p.id_aula    = a.id_aula
                          AND p.id_matricula = mt.id_matricula
    WHERE mt.id_matricula = p_id_matricula;
$$;
-- [fim: fn_aulas_concluidas]

-- [inicio: fn_percentual_progresso]
CREATE OR REPLACE FUNCTION fn_percentual_progresso(p_id_matricula INTEGER)
RETURNS NUMERIC
LANGUAGE plpgsql STABLE
SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
    v_id_curso INTEGER;
    v_total    INTEGER;
BEGIN
    SELECT id_curso INTO v_id_curso FROM matricula WHERE id_matricula = p_id_matricula;
    IF NOT FOUND THEN
        RETURN NULL;                       -- matrícula inexistente
    END IF;

    v_total := fn_total_aulas_curso(v_id_curso);
    IF v_total = 0 THEN
        RETURN 0;                          -- curso sem aulas: evita divisão por zero
    END IF;

    RETURN ROUND(100.0 * fn_aulas_concluidas(p_id_matricula) / v_total, 2);
END;
$$;
-- [fim: fn_percentual_progresso]

-- [inicio: fn_matricula_apta_certificado]
CREATE OR REPLACE FUNCTION fn_matricula_apta_certificado(p_id_matricula INTEGER)
RETURNS BOOLEAN
LANGUAGE plpgsql STABLE
SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
    v_id_curso INTEGER;
    v_total    INTEGER;
BEGIN
    SELECT id_curso INTO v_id_curso FROM matricula WHERE id_matricula = p_id_matricula;
    IF NOT FOUND THEN
        RETURN FALSE;
    END IF;

    -- 1) todas as aulas concluídas (compara contagens, sem arredondar percentual)
    v_total := fn_total_aulas_curso(v_id_curso);
    IF v_total = 0 OR fn_aulas_concluidas(p_id_matricula) < v_total THEN
        RETURN FALSE;
    END IF;

    -- 2) a MELHOR tentativa de cada questionário do curso atinge a nota mínima
    --    (questionário sem nenhuma tentativa conta como reprovado)
    RETURN NOT EXISTS (
        SELECT 1
        FROM questionario q
        JOIN modulo m ON m.id_modulo = q.id_modulo
        WHERE m.id_curso = v_id_curso
          AND COALESCE((SELECT MAX(t.nota)
                        FROM tentativa_questionario t
                        WHERE t.id_matricula    = p_id_matricula
                          AND t.id_questionario = q.id_questionario), -1) < q.nota_minima
    );
END;
$$;
-- [fim: fn_matricula_apta_certificado]

-- [inicio: fn_validar_certificado]
CREATE OR REPLACE FUNCTION fn_validar_certificado(p_codigo UUID)
RETURNS TABLE (aluno VARCHAR, curso VARCHAR, carga_horaria SMALLINT, data_emissao TIMESTAMPTZ)
LANGUAGE sql STABLE
SECURITY DEFINER SET search_path = public, pg_temp
AS $$
    SELECT u.nome, c.titulo, c.carga_horaria, ce.data_emissao
    FROM certificado ce
    JOIN matricula mt ON mt.id_matricula = ce.id_matricula
    JOIN usuario   u  ON u.id_usuario    = mt.id_aluno
    JOIN curso     c  ON c.id_curso      = mt.id_curso
    WHERE ce.codigo_verificacao = p_codigo;
$$;
-- [fim: fn_validar_certificado]
