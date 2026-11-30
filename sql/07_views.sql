-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 07_views.sql
-- Views: consultas prontas para telas e relatórios (Entrega 5).
-- Nenhuma view expõe e-mail, CPF, telefone ou senha (RNF-07).
-- Executar depois do script 04 (a view de progresso usa fn_matricula_apta_certificado).
-- As views de catálogo e de progresso foram reescritas na Entrega 6 depois
-- de medidas com o volume de 1 ano (docs/06, seção 5).
-- =====================================================================

-- [inicio: vw_catalogo_cursos]
CREATE OR REPLACE VIEW vw_catalogo_cursos AS
SELECT c.id_curso,
       c.titulo,
       cat.nome              AS categoria,
       u.nome                AS instrutor,
       c.preco,
       (c.preco = 0)         AS gratuito,
       c.nivel,
       c.carga_horaria,
       COALESCE(cont.qtd_aulas, 0)        AS qtd_aulas,
       COALESCE(cont.minutos_conteudo, 0) AS minutos_conteudo,
       COALESCE(aval.qtd_avaliacoes, 0)   AS qtd_avaliacoes,
       aval.media_avaliacoes
FROM curso c
JOIN categoria cat ON cat.id_categoria = c.id_categoria
JOIN usuario   u   ON u.id_usuario     = c.id_instrutor
-- cada agregado é calculado UMA vez, agrupado por curso, e depois ligado ao
-- curso. Juntar aulas e avaliações no mesmo GROUP BY multiplicaria as linhas.
LEFT JOIN (
    SELECT m.id_curso,
           COUNT(a.id_aula)       AS qtd_aulas,
           SUM(a.duracao_minutos) AS minutos_conteudo
    FROM modulo m
    JOIN aula a ON a.id_modulo = m.id_modulo
    GROUP BY m.id_curso
) cont ON cont.id_curso = c.id_curso
LEFT JOIN (
    SELECT mt.id_curso,
           COUNT(*)               AS qtd_avaliacoes,
           ROUND(AVG(av.nota), 2) AS media_avaliacoes
    FROM matricula mt
    JOIN avaliacao_curso av ON av.id_matricula = mt.id_matricula
    GROUP BY mt.id_curso
) aval ON aval.id_curso = c.id_curso
WHERE c.status = 'PUBLICADO';
-- [fim: vw_catalogo_cursos]

-- [inicio: vw_progresso_matricula]
CREATE OR REPLACE VIEW vw_progresso_matricula AS
SELECT mt.id_matricula,
       mt.id_aluno,
       u.nome          AS aluno,
       c.id_curso,
       c.titulo        AS curso,
       mt.status,
       feitas.qtd      AS aulas_concluidas,
       total.qtd       AS total_aulas,
       CASE WHEN total.qtd = 0 THEN 0
            ELSE ROUND(100.0 * feitas.qtd / total.qtd, 2) END AS percentual,
       -- a regra do certificado continua só na função (RN-10); ela só é chamada
       -- para matrícula ativa que já concluiu todas as aulas
       CASE WHEN mt.status = 'ATIVA' AND total.qtd > 0 AND feitas.qtd = total.qtd
            THEN fn_matricula_apta_certificado(mt.id_matricula)
            ELSE FALSE END AS pronta_para_certificado
FROM matricula mt
JOIN usuario u ON u.id_usuario = mt.id_aluno
JOIN curso   c ON c.id_curso   = mt.id_curso
CROSS JOIN LATERAL (
    SELECT COUNT(*)::INTEGER AS qtd
    FROM modulo md JOIN aula a ON a.id_modulo = md.id_modulo
    WHERE md.id_curso = mt.id_curso
) total
-- conta pelo índice da PK (id_matricula, id_aula). Não precisa juntar com
-- aula/modulo: o trigger tg_progresso_validar (RN-08) garante que todo
-- progresso é de aula do curso da matrícula. Ver Entrega 6, seção 5.
CROSS JOIN LATERAL (
    SELECT COUNT(*)::INTEGER AS qtd
    FROM progresso_aula p
    WHERE p.id_matricula = mt.id_matricula
) feitas
WHERE mt.status IN ('ATIVA', 'CONCLUIDA');
-- [fim: vw_progresso_matricula]

-- [inicio: vw_certificados_emitidos]
CREATE OR REPLACE VIEW vw_certificados_emitidos AS
SELECT ce.codigo_verificacao,
       ce.data_emissao,
       u.nome           AS aluno,
       c.titulo         AS curso,
       i.nome           AS instrutor,
       c.carga_horaria
FROM certificado ce
JOIN matricula mt ON mt.id_matricula = ce.id_matricula
JOIN usuario   u  ON u.id_usuario    = mt.id_aluno
JOIN curso     c  ON c.id_curso      = mt.id_curso
JOIN usuario   i  ON i.id_usuario    = c.id_instrutor;
-- [fim: vw_certificados_emitidos]

-- [inicio: vw_faturamento_mensal]
CREATE OR REPLACE VIEW vw_faturamento_mensal AS
SELECT date_trunc('month', data_confirmacao AT TIME ZONE 'America/Sao_Paulo')::DATE AS mes,
       COUNT(*)              AS pagamentos,
       SUM(valor)            AS faturamento,
       ROUND(AVG(valor), 2)  AS ticket_medio
FROM pagamento
WHERE status = 'APROVADO'
GROUP BY 1;
-- [fim: vw_faturamento_mensal]
