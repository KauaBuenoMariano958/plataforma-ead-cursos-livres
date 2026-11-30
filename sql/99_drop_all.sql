-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 99_drop_all.sql
-- Remove todas as tabelas (e, por CASCADE, views e triggers que
-- dependem delas). Útil para recriar o banco do zero durante os testes.
-- ATENÇÃO: apaga todos os dados. Não executar em produção.
-- Alternativa mais simples: DROP DATABASE plataforma_ead; (conectado ao banco postgres)
-- =====================================================================

-- views, triggers e funções da Entrega 5 (as tabelas levam junto, com CASCADE, as
-- views e os triggers; funções e procedures são removidas explicitamente)
DROP VIEW IF EXISTS vw_faturamento_mensal, vw_certificados_emitidos, vw_progresso_matricula, vw_catalogo_cursos;
DROP PROCEDURE IF EXISTS sp_anonimizar_usuario(INTEGER), sp_emitir_certificado(INTEGER, UUID),
    sp_cancelar_matricula(INTEGER), sp_confirmar_pagamento(INTEGER, BOOLEAN),
    sp_matricular_aluno(INTEGER, INTEGER, VARCHAR, INTEGER);

DROP TABLE IF EXISTS
    avaliacao_curso,
    certificado,
    pagamento,
    tentativa_questionario,
    progresso_aula,
    matricula,
    questionario,
    material,
    aula,
    modulo,
    curso,
    categoria,
    instrutor,
    aluno,
    usuario
CASCADE;

-- Os perfis e usuários do script 08 (ead_*, *_ead) valem para o SERVIDOR
-- inteiro, não só para este banco, e por isso não são apagados aqui. Para
-- removê-los (depois de apagar o banco):
--   DROP ROLE IF EXISTS dba_ead, app_ead, suporte_ead, relatorio_ead, backup_ead,
--       ead_dba, ead_app, ead_suporte, ead_relatorio, ead_backup, ead_owner;

DROP FUNCTION IF EXISTS tg_curso_publicar(), tg_certificado_validar(), tg_avaliacao_validar(),
    tg_tentativa_validar(), tg_progresso_validar(), tg_pagamento_aprovado(),
    tg_matricula_atualizar(), tg_matricula_inserir(),
    fn_validar_certificado(UUID), fn_matricula_apta_certificado(INTEGER),
    fn_percentual_progresso(INTEGER), fn_aulas_concluidas(INTEGER), fn_total_aulas_curso(INTEGER);
