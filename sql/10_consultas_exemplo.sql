-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 10_consultas_exemplo.sql
-- Consultas que demonstram as principais funcionalidades do banco.
-- Executar depois do script 09 (dados de teste).
-- =====================================================================

-- ---------------------------------------------------------------------
-- C01 — Catálogo: cursos publicados com instrutor, categoria, preço,
--       quantidade de aulas e duração total dos vídeos (RF-03, RF-06)
-- ---------------------------------------------------------------------
SELECT c.id_curso,
       c.titulo,
       cat.nome                                   AS categoria,
       u.nome                                     AS instrutor,
       CASE WHEN c.preco = 0 THEN 'Gratuito'
            ELSE 'R$ ' || replace(c.preco::text, '.', ',') END AS preco,
       c.nivel,
       c.carga_horaria                            AS horas_certificado,
       COUNT(a.id_aula)                           AS qtd_aulas,
       COALESCE(SUM(a.duracao_minutos), 0)        AS minutos_de_conteudo
FROM curso c
JOIN categoria cat ON cat.id_categoria = c.id_categoria
JOIN usuario   u   ON u.id_usuario     = c.id_instrutor
LEFT JOIN modulo m ON m.id_curso  = c.id_curso
LEFT JOIN aula   a ON a.id_modulo = m.id_modulo
WHERE c.status = 'PUBLICADO'
GROUP BY c.id_curso, cat.nome, u.nome
ORDER BY c.titulo;

-- ---------------------------------------------------------------------
-- C02 — Grade de um curso: módulos e aulas na ordem certa (RF-04)
-- ---------------------------------------------------------------------
SELECT m.ordem   AS modulo,
       m.titulo  AS titulo_modulo,
       a.ordem   AS aula,
       a.titulo  AS titulo_aula,
       a.tipo,
       a.duracao_minutos
FROM modulo m
JOIN aula a ON a.id_modulo = m.id_modulo
WHERE m.id_curso = 1
ORDER BY m.ordem, a.ordem;

-- ---------------------------------------------------------------------
-- C03 — Progresso de cada matrícula: aulas concluídas / total (RF-10)
--       O percentual é CALCULADO, nunca armazenado (RN-09)
-- ---------------------------------------------------------------------
SELECT mt.id_matricula,
       u.nome    AS aluno,
       c.titulo  AS curso,
       mt.status,
       (SELECT COUNT(*) FROM progresso_aula p WHERE p.id_matricula = mt.id_matricula) AS aulas_concluidas,
       (SELECT COUNT(*) FROM aula a JOIN modulo m ON m.id_modulo = a.id_modulo
         WHERE m.id_curso = mt.id_curso)                                              AS total_aulas,
       ROUND(100.0 *
             (SELECT COUNT(*) FROM progresso_aula p WHERE p.id_matricula = mt.id_matricula) /
             NULLIF((SELECT COUNT(*) FROM aula a JOIN modulo m ON m.id_modulo = a.id_modulo
                      WHERE m.id_curso = mt.id_curso), 0), 1)                         AS percentual
FROM matricula mt
JOIN usuario u ON u.id_usuario = mt.id_aluno
JOIN curso   c ON c.id_curso   = mt.id_curso
WHERE mt.status IN ('ATIVA', 'CONCLUIDA')
ORDER BY percentual DESC, aluno;

-- ---------------------------------------------------------------------
-- C04 — Melhor nota de cada aluno em cada questionário (RF-12, RN-10)
-- ---------------------------------------------------------------------
SELECT u.nome            AS aluno,
       q.titulo          AS questionario,
       q.nota_minima,
       COUNT(*)          AS tentativas,
       MAX(t.nota)       AS melhor_nota,
       CASE WHEN MAX(t.nota) >= q.nota_minima THEN 'Aprovado' ELSE 'Reprovado' END AS situacao
FROM tentativa_questionario t
JOIN questionario q ON q.id_questionario = t.id_questionario
JOIN matricula   mt ON mt.id_matricula   = t.id_matricula
JOIN usuario      u ON u.id_usuario      = mt.id_aluno
GROUP BY u.id_usuario, q.id_questionario
ORDER BY aluno, questionario;

-- ---------------------------------------------------------------------
-- C05 — Validação pública de certificado pelo código (RF-14)
--       Na aplicação, o código vem do QR Code / link do certificado.
-- ---------------------------------------------------------------------
SELECT ce.codigo_verificacao,
       u.nome           AS aluno,
       c.titulo         AS curso,
       c.carga_horaria  AS horas,
       ce.data_emissao::date AS emitido_em
FROM certificado ce
JOIN matricula mt ON mt.id_matricula = ce.id_matricula
JOIN usuario   u  ON u.id_usuario    = mt.id_aluno
JOIN curso     c  ON c.id_curso      = mt.id_curso
WHERE ce.codigo_verificacao = (SELECT codigo_verificacao FROM certificado WHERE id_matricula = 1);

-- ---------------------------------------------------------------------
-- C06 — Faturamento mensal (somente pagamentos aprovados) (RF-16)
-- ---------------------------------------------------------------------
SELECT to_char(date_trunc('month', data_confirmacao), 'MM/YYYY') AS mes,
       COUNT(*)    AS pagamentos,
       SUM(valor)  AS faturamento
FROM pagamento
WHERE status = 'APROVADO'
GROUP BY date_trunc('month', data_confirmacao)
ORDER BY date_trunc('month', data_confirmacao);

-- ---------------------------------------------------------------------
-- C07 — Média das avaliações por curso, incluindo cursos sem avaliação
--       (LEFT JOIN) (RF-15, RF-16)
-- ---------------------------------------------------------------------
SELECT c.titulo,
       COUNT(av.id_avaliacao)   AS qtd_avaliacoes,
       ROUND(AVG(av.nota), 2)   AS media
FROM curso c
LEFT JOIN matricula       mt ON mt.id_curso     = c.id_curso
LEFT JOIN avaliacao_curso av ON av.id_matricula = mt.id_matricula
WHERE c.status <> 'RASCUNHO'
GROUP BY c.id_curso
ORDER BY media DESC NULLS LAST;

-- ---------------------------------------------------------------------
-- C08 — Cursos mais vendidos (matrículas não canceladas) (RF-16)
-- ---------------------------------------------------------------------
SELECT c.titulo,
       COUNT(mt.id_matricula) AS matriculas
FROM curso c
JOIN matricula mt ON mt.id_curso = c.id_curso
WHERE mt.status <> 'CANCELADA'
GROUP BY c.id_curso
ORDER BY matriculas DESC, c.titulo;

-- ---------------------------------------------------------------------
-- C09 — Histórico de matrículas de um aluno (mostra a rematrícula, D-06)
-- ---------------------------------------------------------------------
SELECT mt.id_matricula, c.titulo, mt.data_matricula::date, mt.status, mt.data_conclusao::date
FROM matricula mt
JOIN curso c ON c.id_curso = mt.id_curso
WHERE mt.id_aluno = (SELECT id_usuario FROM usuario WHERE email = 'igor.martins@email.com')
ORDER BY mt.data_matricula;

-- ---------------------------------------------------------------------
-- C10 — Valor pago x preço atual (RN-07: o histórico não muda quando o
--       preço do curso muda)
-- ---------------------------------------------------------------------
SELECT c.titulo, c.preco AS preco_atual, p.valor AS valor_pago, p.data_confirmacao::date AS pago_em
FROM pagamento p
JOIN matricula mt ON mt.id_matricula = p.id_matricula
JOIN curso     c  ON c.id_curso      = mt.id_curso
WHERE p.status = 'APROVADO' AND c.id_curso = 3;

-- ---------------------------------------------------------------------
-- C11 — Quantidade de cursos publicados por categoria, inclusive
--       categorias vazias
-- ---------------------------------------------------------------------
SELECT cat.nome AS categoria,
       COUNT(c.id_curso) AS cursos_publicados
FROM categoria cat
LEFT JOIN curso c ON c.id_categoria = cat.id_categoria AND c.status = 'PUBLICADO'
GROUP BY cat.id_categoria
ORDER BY cursos_publicados DESC, categoria;

-- ---------------------------------------------------------------------
-- C12 — Alunos menores de idade (tratamento especial pela LGPD, art. 14)
-- ---------------------------------------------------------------------
SELECT u.nome,
       a.data_nascimento,
       date_part('year', age(a.data_nascimento))::int AS idade
FROM aluno a
JOIN usuario u ON u.id_usuario = a.id_usuario
WHERE age(a.data_nascimento) < INTERVAL '18 years';

-- ---------------------------------------------------------------------
-- C13 — Login: conferência da senha com o hash bcrypt (RNF-05)
--       Retorna o usuário somente se a senha estiver correta.
-- ---------------------------------------------------------------------
SELECT id_usuario, nome, administrador
FROM usuario
WHERE email = 'ana.souza@email.com'
  AND senha_hash = crypt('Senha@123', senha_hash)
  AND ativo;
