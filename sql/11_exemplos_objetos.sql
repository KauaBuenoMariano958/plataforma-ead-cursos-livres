-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 11_exemplos_objetos.sql
-- Exemplos de uso de cada function, procedure, trigger e view da Entrega 5.
-- Executar com psql (usa \gset) depois do script 09. Tudo roda dentro de uma transação que
-- termina em ROLLBACK, então o banco volta ao estado original.
-- Cada bloco "-- [inicio: nome]" é o exemplo mostrado na documentação.
-- =====================================================================

BEGIN;

-- [inicio: ex_fn_percentual_progresso]
SELECT id_matricula, fn_aulas_concluidas(id_matricula) AS feitas,
       fn_total_aulas_curso(id_curso) AS total,
       fn_percentual_progresso(id_matricula) AS percentual
FROM matricula
WHERE id_matricula IN (1, 3, 9)
ORDER BY id_matricula;
-- [fim: ex_fn_percentual_progresso]

-- [inicio: ex_fn_matricula_apta_certificado]
SELECT id_matricula, status, fn_matricula_apta_certificado(id_matricula) AS apta
FROM matricula
WHERE id_matricula IN (1, 3, 8)
ORDER BY id_matricula;
-- [fim: ex_fn_matricula_apta_certificado]

-- [inicio: ex_fn_validar_certificado]
SELECT * FROM fn_validar_certificado(
    (SELECT codigo_verificacao FROM certificado WHERE id_matricula = 1));
-- [fim: ex_fn_validar_certificado]

-- [inicio: ex_sp_matricular_aluno]
-- Gustavo (aluno 8) compra o curso de SQL (id 1) por PIX
CALL sp_matricular_aluno(8, 1, 'PIX', NULL);

SELECT m.id_matricula, m.status AS status_matricula,
       p.valor, p.forma_pagamento, p.status AS status_pagamento
FROM matricula m
JOIN pagamento p ON p.id_matricula = m.id_matricula
WHERE m.id_aluno = 8 AND m.id_curso = 1;
-- [fim: ex_sp_matricular_aluno]

-- [inicio: ex_sp_confirmar_pagamento]
-- A operadora aprovou o pagamento criado no exemplo anterior
SELECT id_pagamento FROM pagamento ORDER BY id_pagamento DESC LIMIT 1 \gset
CALL sp_confirmar_pagamento(:id_pagamento, TRUE);

SELECT m.status AS status_matricula, p.status AS status_pagamento,
       p.data_confirmacao IS NOT NULL AS tem_data_confirmacao
FROM matricula m
JOIN pagamento p ON p.id_matricula = m.id_matricula
WHERE m.id_aluno = 8 AND m.id_curso = 1;
-- [fim: ex_sp_confirmar_pagamento]

-- [inicio: ex_sp_cancelar_matricula]
CALL sp_cancelar_matricula(5);   -- Gustavo desiste do Excel (boleto nunca pago)
SELECT id_matricula, status FROM matricula WHERE id_matricula = 5;
-- [fim: ex_sp_cancelar_matricula]

-- [inicio: ex_sp_emitir_certificado]
-- Caio (matrícula 3) termina as aulas que faltavam e passa no questionário 2
INSERT INTO progresso_aula (id_matricula, id_aula) VALUES (3, 4), (3, 5), (3, 6);
INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota) VALUES (3, 2, 7.50);

CALL sp_emitir_certificado(3, NULL);

SELECT m.status, m.data_conclusao IS NOT NULL AS tem_data_conclusao,
       ce.codigo_verificacao IS NOT NULL      AS tem_certificado
FROM matricula m
JOIN certificado ce ON ce.id_matricula = m.id_matricula
WHERE m.id_matricula = 3;
-- [fim: ex_sp_emitir_certificado]

-- [inicio: ex_sp_anonimizar_usuario]
CALL sp_anonimizar_usuario(6);   -- Caio pede a exclusão dos dados (LGPD)

SELECT u.id_usuario, u.nome, u.email, u.cpf, u.telefone, u.ativo,
       a.data_nascimento, a.escolaridade
FROM usuario u
JOIN aluno a ON a.id_usuario = u.id_usuario
WHERE u.id_usuario = 6;
-- [fim: ex_sp_anonimizar_usuario]

ROLLBACK;

-- Os triggers e as views não são chamados: eles reagem a INSERT/UPDATE e
-- são consultados como tabelas. Seus exemplos estão em docs/05 e em
-- testes/testes_regras.sql.

-- [inicio: ex_vw_catalogo_cursos]
SELECT id_curso, titulo, categoria, instrutor, preco, gratuito, qtd_aulas, media_avaliacoes
FROM vw_catalogo_cursos
ORDER BY titulo;
-- [fim: ex_vw_catalogo_cursos]

-- [inicio: ex_vw_progresso_matricula]
SELECT aluno, curso, status, aulas_concluidas, total_aulas, percentual, pronta_para_certificado
FROM vw_progresso_matricula
ORDER BY percentual DESC, aluno;
-- [fim: ex_vw_progresso_matricula]

-- [inicio: ex_vw_certificados_emitidos]
SELECT aluno, curso, instrutor, carga_horaria, data_emissao::DATE AS emitido_em
FROM vw_certificados_emitidos
ORDER BY data_emissao;
-- [fim: ex_vw_certificados_emitidos]

-- [inicio: ex_vw_faturamento_mensal]
SELECT mes, pagamentos, faturamento, ticket_medio
FROM vw_faturamento_mensal
ORDER BY mes;
-- [fim: ex_vw_faturamento_mensal]
