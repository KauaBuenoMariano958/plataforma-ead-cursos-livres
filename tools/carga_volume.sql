-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- tools/carga_volume.sql
-- Gera o volume estimado de 1 ANO de operação para o planejamento de
-- capacidade (Entrega 6). NÃO é dado de teste e NÃO roda no banco
-- principal: usar um banco separado criado com os scripts 02 a 07.
--
--   createdb ead_volume
--   (scripts 02 a 07 em ead_volume)
--   psql -d ead_volume -v escala=1 -f tools/carga_volume.sql
--
-- Premissas do 1º ano (escala = 1), definidas pelo grupo (seção 4 da
-- documentação): 5.000 alunos, 40 instrutores, 60 cursos com 5 módulos
-- de 6 aulas, cerca de 2 matrículas por aluno.
-- Os dados passam pelos MESMOS triggers da produção: o volume gerado
-- respeita todas as regras de negócio.
-- =====================================================================

\if :{?escala}
\else
  \set escala 1
\endif
\timing on

BEGIN;

-- um único hash bcrypt para todos (gerar 5.000 hashes levaria minutos e
-- o tamanho da coluna é o mesmo)
SELECT crypt('Senha@123', gen_salt('bf', 8)) AS hash \gset

-- alunos: ids 1 .. 5000*escala
INSERT INTO usuario (nome, email, cpf, senha_hash, telefone, data_cadastro)
SELECT 'Aluno Exemplo ' || g, 'aluno' || g || '@email.com', lpad(g::TEXT, 11, '0'), :'hash',
       '(11) 9' || lpad(g::TEXT, 8, '0'), TIMESTAMPTZ '2026-01-01' + random() * INTERVAL '365 days'
FROM generate_series(1, 5000 * :escala) g;

INSERT INTO aluno (id_usuario, data_nascimento, escolaridade)
SELECT id_usuario, DATE '1965-01-01' + (random() * 16000)::INTEGER,
       (ARRAY['FUNDAMENTAL', 'MEDIO', 'SUPERIOR', 'POS_GRADUACAO'])[1 + id_usuario % 4]
FROM usuario;

-- instrutores
INSERT INTO usuario (nome, email, cpf, senha_hash, data_cadastro)
SELECT 'Instrutor Exemplo ' || g, 'instrutor' || g || '@ead.com', lpad((90000000 + g)::TEXT, 11, '0'), :'hash', TIMESTAMPTZ '2026-01-01'
FROM generate_series(1, 40 * :escala) g;

INSERT INTO instrutor (id_usuario, area_atuacao, biografia)
SELECT id_usuario, 'Área ' || (id_usuario % 8), repeat('Experiência profissional e acadêmica. ', 8)
FROM usuario WHERE email LIKE 'instrutor%';

INSERT INTO categoria (nome, descricao)
SELECT 'Categoria ' || g, 'Descrição da categoria ' || g FROM generate_series(1, 8) g;

-- cursos (1 em cada 4 é gratuito)
INSERT INTO curso (id_instrutor, id_categoria, titulo, descricao, preco, carga_horaria, nivel, data_criacao)
SELECT (SELECT MIN(id_usuario) FROM instrutor) + (g % (40 * :escala)), 1 + g % 8,
       'Curso Exemplo ' || g, repeat('Descrição detalhada do curso, com objetivos e público-alvo. ', 5),
       CASE WHEN g % 4 = 0 THEN 0 ELSE 49.90 + (g % 5) * 25 END,
       10 + g % 30, (ARRAY['INICIANTE', 'INTERMEDIARIO', 'AVANCADO'])[1 + g % 3], TIMESTAMPTZ '2025-12-01'
FROM generate_series(1, 60 * :escala) g;

INSERT INTO modulo (id_curso, titulo, descricao, ordem)
SELECT c.id_curso, 'Módulo ' || m, 'Conteúdo do módulo ' || m, m
FROM curso c CROSS JOIN generate_series(1, 5) m;

INSERT INTO aula (id_modulo, titulo, tipo, url_conteudo, duracao_minutos, ordem)
SELECT md.id_modulo, 'Aula ' || a, CASE WHEN a = 6 THEN 'TEXTO' ELSE 'VIDEO' END,
       'https://videos.ead.com/' || md.id_modulo || '/' || a, 8 + (md.id_modulo + a) % 20, a
FROM modulo md CROSS JOIN generate_series(1, 6) a;

INSERT INTO material (id_aula, titulo, tipo, url)
SELECT id_aula, 'Material da aula ' || id_aula, 'PDF', 'https://arquivos.ead.com/' || id_aula || '.pdf'
FROM aula WHERE id_aula % 2 = 0;

INSERT INTO questionario (id_modulo, titulo, nota_minima)
SELECT id_modulo, 'Avaliação do módulo ' || ordem, 6.00 FROM modulo;

UPDATE curso SET status = 'PUBLICADO', data_publicacao = TIMESTAMPTZ '2025-12-15';

-- matrículas: 1 a 3 cursos por aluno (média 2); o trigger define o status
INSERT INTO matricula (id_aluno, id_curso, data_matricula)
SELECT a.id_usuario,
       1 + (a.id_usuario * 7 + k * 13) % (60 * :escala),
       TIMESTAMPTZ '2026-01-01' + random() * INTERVAL '330 days'
FROM aluno a
CROSS JOIN generate_series(1, 3) k
WHERE k <= 1 + a.id_usuario % 3;

-- pagamentos: 92% aprovados (o trigger ativa a matrícula), o resto pendente
INSERT INTO pagamento (id_matricula, valor, forma_pagamento, status, data_criacao, data_confirmacao)
SELECT mt.id_matricula, c.preco, (ARRAY['PIX', 'CARTAO', 'BOLETO'])[1 + mt.id_matricula % 3],
       CASE WHEN mt.id_matricula % 25 < 23 THEN 'APROVADO' ELSE 'PENDENTE' END,
       mt.data_matricula,
       CASE WHEN mt.id_matricula % 25 < 23 THEN mt.data_matricula + INTERVAL '5 minutes' END
FROM matricula mt JOIN curso c ON c.id_curso = mt.id_curso
WHERE mt.status = 'PENDENTE';

-- progresso: cada matrícula ativa avança de 0% a 100% (varia pelo id)
INSERT INTO progresso_aula (id_matricula, id_aula, data_conclusao)
SELECT x.id_matricula, x.id_aula, x.data_matricula + x.posicao * INTERVAL '1 day'
FROM (
    SELECT mt.id_matricula, mt.data_matricula, a.id_aula,
           ROW_NUMBER() OVER (PARTITION BY mt.id_matricula ORDER BY md.ordem, a.ordem) AS posicao,
           (mt.id_matricula % 10) / 9.0 AS fracao
    FROM matricula mt
    JOIN modulo md ON md.id_curso = mt.id_curso
    JOIN aula a    ON a.id_modulo = md.id_modulo
    WHERE mt.status = 'ATIVA'
) x
WHERE x.posicao <= ROUND(x.fracao * 30);

-- tentativas: questionário de cada módulo que o aluno terminou
INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota, data_tentativa)
SELECT mt.id_matricula, q.id_questionario, ROUND((4 + random() * 6)::NUMERIC, 2), now()
FROM matricula mt
JOIN modulo md      ON md.id_curso  = mt.id_curso
JOIN questionario q ON q.id_modulo  = md.id_modulo
WHERE mt.status = 'ATIVA'
  AND NOT EXISTS (SELECT 1 FROM aula a WHERE a.id_modulo = md.id_modulo
                  AND NOT EXISTS (SELECT 1 FROM progresso_aula p
                                  WHERE p.id_matricula = mt.id_matricula AND p.id_aula = a.id_aula));

-- segunda tentativa de quem reprovou
INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota, data_tentativa)
SELECT id_matricula, id_questionario, ROUND((6 + random() * 4)::NUMERIC, 2), now()
FROM tentativa_questionario WHERE nota < 6;

-- conclusões (o trigger confere RN-10 de novo) e certificados
UPDATE matricula SET status = 'CONCLUIDA'
WHERE status = 'ATIVA' AND fn_matricula_apta_certificado(id_matricula);

INSERT INTO certificado (id_matricula, data_emissao)
SELECT id_matricula, data_conclusao FROM matricula WHERE status = 'CONCLUIDA';

-- avaliações de 40% dos alunos ativos ou concluídos
INSERT INTO avaliacao_curso (id_matricula, nota, comentario)
SELECT id_matricula, 1 + id_matricula % 5,
       CASE WHEN id_matricula % 2 = 0 THEN 'Comentário de exemplo sobre o curso, com a opinião do aluno.' END
FROM matricula WHERE status IN ('ATIVA', 'CONCLUIDA') AND id_matricula % 5 IN (0, 1);

-- 3% de cancelamentos
UPDATE matricula SET status = 'CANCELADA'
WHERE status IN ('PENDENTE', 'ATIVA') AND id_matricula % 33 = 0;

COMMIT;

VACUUM ANALYZE;

-- ---------------------------------------------------------------------
-- Resultado: linhas e espaço em disco por tabela (dados + índices + TOAST)
-- ---------------------------------------------------------------------
SELECT c.relname                                        AS tabela,
       c.reltuples::BIGINT                              AS linhas,
       pg_size_pretty(pg_table_size(c.oid))             AS dados,
       pg_size_pretty(pg_indexes_size(c.oid))           AS indices,
       pg_size_pretty(pg_total_relation_size(c.oid))    AS total,
       pg_total_relation_size(c.oid)                    AS total_bytes
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind = 'r'
ORDER BY pg_total_relation_size(c.oid) DESC;

SELECT pg_size_pretty(pg_database_size(current_database())) AS tamanho_do_banco,
       pg_database_size(current_database())                 AS bytes;
