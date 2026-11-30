-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- tools/medir_consultas.sql
-- Mede o tempo das consultas principais no banco com volume de 1 ano
-- (gerado por tools/carga_volume.sql). Meta RNF-09: < 200 ms.
-- Cada consulta roda 3 vezes; vale a última (cache já aquecido, como em
-- produção). O EXPLAIN ANALYZE mostra o tempo de execução e o plano.
-- =====================================================================

\pset pager off

\echo '== M1 catálogo (vitrine)'
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_catalogo_cursos ORDER BY titulo;
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_catalogo_cursos ORDER BY titulo;
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_catalogo_cursos ORDER BY titulo;

\echo '== M2 progresso de um aluno (tela "meus cursos")'
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_progresso_matricula WHERE id_aluno = 1234;
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_progresso_matricula WHERE id_aluno = 1234;
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_progresso_matricula WHERE id_aluno = 1234;

\echo '== M3 login por e-mail + bcrypt'
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT id_usuario FROM usuario WHERE email = 'aluno1234@email.com' AND senha_hash = crypt('Senha@123', senha_hash);
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT id_usuario FROM usuario WHERE email = 'aluno1234@email.com' AND senha_hash = crypt('Senha@123', senha_hash);
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT id_usuario FROM usuario WHERE email = 'aluno1234@email.com' AND senha_hash = crypt('Senha@123', senha_hash);

\echo '== M4 validação de certificado pelo código'
SELECT codigo_verificacao AS codigo FROM certificado ORDER BY id_certificado LIMIT 1 OFFSET 500 \gset
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM fn_validar_certificado(:'codigo');
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM fn_validar_certificado(:'codigo');
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM fn_validar_certificado(:'codigo');

\echo '== M5 faturamento mensal (relatório)'
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_faturamento_mensal ORDER BY mes;
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_faturamento_mensal ORDER BY mes;
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT * FROM vw_faturamento_mensal ORDER BY mes;

\echo '== M6 registrar aula concluída (escrita com trigger)'
BEGIN;
SELECT mt.id_matricula AS mat, a.id_aula AS aula
FROM matricula mt JOIN modulo md ON md.id_curso = mt.id_curso JOIN aula a ON a.id_modulo = md.id_modulo
WHERE mt.status = 'ATIVA'
  AND NOT EXISTS (SELECT 1 FROM progresso_aula p WHERE p.id_matricula = mt.id_matricula AND p.id_aula = a.id_aula)
LIMIT 1 \gset
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (:mat, :aula);
ROLLBACK;

\echo '== M7 progresso de TODAS as matrículas (relatório pesado)'
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT COUNT(*) FROM vw_progresso_matricula WHERE pronta_para_certificado;
EXPLAIN (ANALYZE, SUMMARY ON, COSTS OFF) SELECT COUNT(*) FROM vw_progresso_matricula WHERE pronta_para_certificado;
