-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 03_constraints_indices.sql
-- Chaves estrangeiras (ALTER TABLE) e índices.
-- Executar conectado ao banco plataforma_ead, depois do script 02.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. CHAVES ESTRANGEIRAS
--    RESTRICT  -> protege histórico (usuários, matrículas, pagamentos...)
--    CASCADE   -> "árvore de conteúdo" (curso > módulo > aula > material)
-- ---------------------------------------------------------------------

-- Especializações de usuario
ALTER TABLE aluno
    ADD CONSTRAINT fk_aluno_usuario
    FOREIGN KEY (id_usuario) REFERENCES usuario (id_usuario) ON DELETE RESTRICT;

ALTER TABLE instrutor
    ADD CONSTRAINT fk_instrutor_usuario
    FOREIGN KEY (id_usuario) REFERENCES usuario (id_usuario) ON DELETE RESTRICT;

-- Curso
ALTER TABLE curso
    ADD CONSTRAINT fk_curso_instrutor
    FOREIGN KEY (id_instrutor) REFERENCES instrutor (id_usuario) ON DELETE RESTRICT;

ALTER TABLE curso
    ADD CONSTRAINT fk_curso_categoria
    FOREIGN KEY (id_categoria) REFERENCES categoria (id_categoria) ON DELETE RESTRICT;

-- Árvore de conteúdo (CASCADE)
ALTER TABLE modulo
    ADD CONSTRAINT fk_modulo_curso
    FOREIGN KEY (id_curso) REFERENCES curso (id_curso) ON DELETE CASCADE;

ALTER TABLE aula
    ADD CONSTRAINT fk_aula_modulo
    FOREIGN KEY (id_modulo) REFERENCES modulo (id_modulo) ON DELETE CASCADE;

ALTER TABLE material
    ADD CONSTRAINT fk_material_aula
    FOREIGN KEY (id_aula) REFERENCES aula (id_aula) ON DELETE CASCADE;

ALTER TABLE questionario
    ADD CONSTRAINT fk_questionario_modulo
    FOREIGN KEY (id_modulo) REFERENCES modulo (id_modulo) ON DELETE CASCADE;

-- Matrícula
ALTER TABLE matricula
    ADD CONSTRAINT fk_matricula_aluno
    FOREIGN KEY (id_aluno) REFERENCES aluno (id_usuario) ON DELETE RESTRICT;

ALTER TABLE matricula
    ADD CONSTRAINT fk_matricula_curso
    FOREIGN KEY (id_curso) REFERENCES curso (id_curso) ON DELETE RESTRICT;

-- Tudo que depende da matrícula (histórico — RESTRICT)
ALTER TABLE progresso_aula
    ADD CONSTRAINT fk_progresso_aula_matricula
    FOREIGN KEY (id_matricula) REFERENCES matricula (id_matricula) ON DELETE RESTRICT;

ALTER TABLE progresso_aula
    ADD CONSTRAINT fk_progresso_aula_aula
    FOREIGN KEY (id_aula) REFERENCES aula (id_aula) ON DELETE RESTRICT;

ALTER TABLE tentativa_questionario
    ADD CONSTRAINT fk_tentativa_matricula
    FOREIGN KEY (id_matricula) REFERENCES matricula (id_matricula) ON DELETE RESTRICT;

ALTER TABLE tentativa_questionario
    ADD CONSTRAINT fk_tentativa_questionario
    FOREIGN KEY (id_questionario) REFERENCES questionario (id_questionario) ON DELETE RESTRICT;

ALTER TABLE pagamento
    ADD CONSTRAINT fk_pagamento_matricula
    FOREIGN KEY (id_matricula) REFERENCES matricula (id_matricula) ON DELETE RESTRICT;

ALTER TABLE certificado
    ADD CONSTRAINT fk_certificado_matricula
    FOREIGN KEY (id_matricula) REFERENCES matricula (id_matricula) ON DELETE RESTRICT;

ALTER TABLE avaliacao_curso
    ADD CONSTRAINT fk_avaliacao_curso_matricula
    FOREIGN KEY (id_matricula) REFERENCES matricula (id_matricula) ON DELETE RESTRICT;

-- ---------------------------------------------------------------------
-- 2. ÍNDICE ÚNICO PARCIAL — RN-04
--    Um aluno não pode ter duas matrículas NÃO canceladas no mesmo curso,
--    mas pode se rematricular depois de cancelar (decisão D-06).
-- ---------------------------------------------------------------------
CREATE UNIQUE INDEX ux_matricula_aluno_curso_ativa
    ON matricula (id_aluno, id_curso)
    WHERE status <> 'CANCELADA';

-- ---------------------------------------------------------------------
-- 3. ÍNDICES DE DESEMPENHO
--    O PostgreSQL cria índice automaticamente para PK e UNIQUE, mas NÃO
--    para chaves estrangeiras. Sem índice na FK, cada JOIN e cada
--    verificação de RESTRICT/CASCADE varre a tabela filha inteira.
--    FKs que já são a 1ª coluna de uma PK/UNIQUE não precisam de índice
--    extra (ex.: modulo.id_curso está coberto por uq_modulo_curso_ordem).
-- ---------------------------------------------------------------------

-- FKs sem índice automático
CREATE INDEX ix_curso_instrutor           ON curso (id_instrutor);
CREATE INDEX ix_curso_categoria           ON curso (id_categoria);
CREATE INDEX ix_material_aula             ON material (id_aula);
CREATE INDEX ix_questionario_modulo       ON questionario (id_modulo);
CREATE INDEX ix_matricula_aluno           ON matricula (id_aluno);
CREATE INDEX ix_matricula_curso           ON matricula (id_curso);
CREATE INDEX ix_progresso_aula_aula       ON progresso_aula (id_aula);
CREATE INDEX ix_tentativa_matricula_questionario ON tentativa_questionario (id_matricula, id_questionario);
CREATE INDEX ix_tentativa_questionario    ON tentativa_questionario (id_questionario);
CREATE INDEX ix_pagamento_matricula       ON pagamento (id_matricula);

-- Consultas frequentes
-- Catálogo: filtra cursos por status (PUBLICADO)
CREATE INDEX ix_curso_status              ON curso (status);
-- Relatório de faturamento: pagamentos aprovados por período
CREATE INDEX ix_pagamento_data_confirmacao ON pagamento (data_confirmacao)
    WHERE status = 'APROVADO';
