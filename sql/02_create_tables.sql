-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 02_create_tables.sql
-- Cria as 15 tabelas com PK, NOT NULL, DEFAULT, UNIQUE e CHECK.
-- As chaves estrangeiras e os índices ficam no script 03 (ALTER TABLE).
-- Executar conectado ao banco plataforma_ead.
-- =====================================================================

-- pgcrypto: fornece crypt() e gen_salt() para gerar o hash bcrypt das senhas.
-- (gen_random_uuid() já é nativo no PostgreSQL 13+)
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------------
-- USUARIO — dados comuns a qualquer pessoa da plataforma
-- ---------------------------------------------------------------------
CREATE TABLE usuario (
    id_usuario     INTEGER      GENERATED ALWAYS AS IDENTITY,
    nome           VARCHAR(100) NOT NULL,
    email          VARCHAR(150) NOT NULL,
    cpf            CHAR(11),
    senha_hash     VARCHAR(100) NOT NULL,
    telefone       VARCHAR(20),
    administrador  BOOLEAN      NOT NULL DEFAULT FALSE,
    ativo          BOOLEAN      NOT NULL DEFAULT TRUE,
    data_cadastro  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT pk_usuario             PRIMARY KEY (id_usuario),
    CONSTRAINT uq_usuario_email       UNIQUE (email),
    CONSTRAINT uq_usuario_cpf         UNIQUE (cpf),
    CONSTRAINT ck_usuario_cpf_digitos CHECK (cpf ~ '^[0-9]{11}$')
);

-- ---------------------------------------------------------------------
-- ALUNO — especialização de USUARIO (PK = FK)
-- ---------------------------------------------------------------------
CREATE TABLE aluno (
    id_usuario       INTEGER     NOT NULL,
    data_nascimento  DATE        NOT NULL,
    escolaridade     VARCHAR(20),
    CONSTRAINT pk_aluno                  PRIMARY KEY (id_usuario),
    CONSTRAINT ck_aluno_data_nascimento  CHECK (data_nascimento <= CURRENT_DATE),
    CONSTRAINT ck_aluno_escolaridade     CHECK (escolaridade IN ('FUNDAMENTAL', 'MEDIO', 'SUPERIOR', 'POS_GRADUACAO'))
);

-- ---------------------------------------------------------------------
-- INSTRUTOR — especialização de USUARIO (PK = FK)
-- ---------------------------------------------------------------------
CREATE TABLE instrutor (
    id_usuario    INTEGER      NOT NULL,
    area_atuacao  VARCHAR(100) NOT NULL,
    biografia     TEXT,
    CONSTRAINT pk_instrutor PRIMARY KEY (id_usuario)
);

-- ---------------------------------------------------------------------
-- CATEGORIA
-- ---------------------------------------------------------------------
CREATE TABLE categoria (
    id_categoria  INTEGER      GENERATED ALWAYS AS IDENTITY,
    nome          VARCHAR(60)  NOT NULL,
    descricao     VARCHAR(255),
    CONSTRAINT pk_categoria      PRIMARY KEY (id_categoria),
    CONSTRAINT uq_categoria_nome UNIQUE (nome)
);

-- ---------------------------------------------------------------------
-- CURSO
-- ---------------------------------------------------------------------
CREATE TABLE curso (
    id_curso         INTEGER       GENERATED ALWAYS AS IDENTITY,
    id_instrutor     INTEGER       NOT NULL,
    id_categoria     INTEGER       NOT NULL,
    titulo           VARCHAR(150)  NOT NULL,
    descricao        TEXT          NOT NULL,
    preco            NUMERIC(10,2) NOT NULL DEFAULT 0,
    carga_horaria    SMALLINT      NOT NULL,
    nivel            VARCHAR(13)   NOT NULL,
    status           VARCHAR(9)    NOT NULL DEFAULT 'RASCUNHO',
    data_criacao     TIMESTAMPTZ   NOT NULL DEFAULT now(),
    data_publicacao  TIMESTAMPTZ,
    CONSTRAINT pk_curso               PRIMARY KEY (id_curso),
    CONSTRAINT ck_curso_preco         CHECK (preco >= 0),
    CONSTRAINT ck_curso_carga_horaria CHECK (carga_horaria > 0),
    CONSTRAINT ck_curso_nivel         CHECK (nivel IN ('INICIANTE', 'INTERMEDIARIO', 'AVANCADO')),
    CONSTRAINT ck_curso_status        CHECK (status IN ('RASCUNHO', 'PUBLICADO', 'ARQUIVADO')),
    -- curso publicado precisa ter data de publicação
    CONSTRAINT ck_curso_publicacao    CHECK (status <> 'PUBLICADO' OR data_publicacao IS NOT NULL)
);

-- ---------------------------------------------------------------------
-- MODULO
-- ---------------------------------------------------------------------
CREATE TABLE modulo (
    id_modulo  INTEGER      GENERATED ALWAYS AS IDENTITY,
    id_curso   INTEGER      NOT NULL,
    titulo     VARCHAR(150) NOT NULL,
    descricao  VARCHAR(500),
    ordem      SMALLINT     NOT NULL,
    CONSTRAINT pk_modulo             PRIMARY KEY (id_modulo),
    CONSTRAINT ck_modulo_ordem       CHECK (ordem > 0),
    CONSTRAINT uq_modulo_curso_ordem UNIQUE (id_curso, ordem)
);

-- ---------------------------------------------------------------------
-- AULA
-- ---------------------------------------------------------------------
CREATE TABLE aula (
    id_aula          INTEGER      GENERATED ALWAYS AS IDENTITY,
    id_modulo        INTEGER      NOT NULL,
    titulo           VARCHAR(150) NOT NULL,
    tipo             VARCHAR(5)   NOT NULL,
    url_conteudo     VARCHAR(500) NOT NULL,
    duracao_minutos  SMALLINT     NOT NULL,
    ordem            SMALLINT     NOT NULL,
    CONSTRAINT pk_aula              PRIMARY KEY (id_aula),
    CONSTRAINT ck_aula_tipo         CHECK (tipo IN ('VIDEO', 'TEXTO')),
    CONSTRAINT ck_aula_duracao      CHECK (duracao_minutos > 0),
    CONSTRAINT ck_aula_ordem        CHECK (ordem > 0),
    CONSTRAINT uq_aula_modulo_ordem UNIQUE (id_modulo, ordem)
);

-- ---------------------------------------------------------------------
-- MATERIAL
-- ---------------------------------------------------------------------
CREATE TABLE material (
    id_material  INTEGER      GENERATED ALWAYS AS IDENTITY,
    id_aula      INTEGER      NOT NULL,
    titulo       VARCHAR(150) NOT NULL,
    tipo         VARCHAR(7)   NOT NULL,
    url          VARCHAR(500) NOT NULL,
    CONSTRAINT pk_material      PRIMARY KEY (id_material),
    CONSTRAINT ck_material_tipo CHECK (tipo IN ('PDF', 'LINK', 'ARQUIVO'))
);

-- ---------------------------------------------------------------------
-- QUESTIONARIO
-- ---------------------------------------------------------------------
CREATE TABLE questionario (
    id_questionario  INTEGER      GENERATED ALWAYS AS IDENTITY,
    id_modulo        INTEGER      NOT NULL,
    titulo           VARCHAR(150) NOT NULL,
    nota_minima      NUMERIC(4,2) NOT NULL DEFAULT 6.00,
    CONSTRAINT pk_questionario             PRIMARY KEY (id_questionario),
    CONSTRAINT ck_questionario_nota_minima CHECK (nota_minima BETWEEN 0 AND 10)
);

-- ---------------------------------------------------------------------
-- MATRICULA — associativa ALUNO x CURSO
-- ---------------------------------------------------------------------
CREATE TABLE matricula (
    id_matricula    INTEGER     GENERATED ALWAYS AS IDENTITY,
    id_aluno        INTEGER     NOT NULL,
    id_curso        INTEGER     NOT NULL,
    data_matricula  TIMESTAMPTZ NOT NULL DEFAULT now(),
    status          VARCHAR(9)  NOT NULL DEFAULT 'PENDENTE',
    data_conclusao  TIMESTAMPTZ,
    CONSTRAINT pk_matricula           PRIMARY KEY (id_matricula),
    CONSTRAINT ck_matricula_status    CHECK (status IN ('PENDENTE', 'ATIVA', 'CONCLUIDA', 'CANCELADA')),
    -- data de conclusão preenchida se, e somente se, a matrícula estiver concluída
    CONSTRAINT ck_matricula_conclusao CHECK ((status = 'CONCLUIDA') = (data_conclusao IS NOT NULL))
);

-- ---------------------------------------------------------------------
-- PROGRESSO_AULA — associativa MATRICULA x AULA (PK composta)
-- ---------------------------------------------------------------------
CREATE TABLE progresso_aula (
    id_matricula    INTEGER     NOT NULL,
    id_aula         INTEGER     NOT NULL,
    data_conclusao  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT pk_progresso_aula PRIMARY KEY (id_matricula, id_aula)
);

-- ---------------------------------------------------------------------
-- TENTATIVA_QUESTIONARIO — associativa MATRICULA x QUESTIONARIO
-- ---------------------------------------------------------------------
CREATE TABLE tentativa_questionario (
    id_tentativa     INTEGER      GENERATED ALWAYS AS IDENTITY,
    id_matricula     INTEGER      NOT NULL,
    id_questionario  INTEGER      NOT NULL,
    nota             NUMERIC(4,2) NOT NULL,
    data_tentativa   TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT pk_tentativa_questionario PRIMARY KEY (id_tentativa),
    CONSTRAINT ck_tentativa_nota         CHECK (nota BETWEEN 0 AND 10)
);

-- ---------------------------------------------------------------------
-- PAGAMENTO
-- ---------------------------------------------------------------------
CREATE TABLE pagamento (
    id_pagamento      INTEGER       GENERATED ALWAYS AS IDENTITY,
    id_matricula      INTEGER       NOT NULL,
    valor             NUMERIC(10,2) NOT NULL,
    forma_pagamento   VARCHAR(6)    NOT NULL,
    status            VARCHAR(8)    NOT NULL DEFAULT 'PENDENTE',
    data_criacao      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    data_confirmacao  TIMESTAMPTZ,
    CONSTRAINT pk_pagamento             PRIMARY KEY (id_pagamento),
    CONSTRAINT ck_pagamento_valor       CHECK (valor > 0),
    CONSTRAINT ck_pagamento_forma       CHECK (forma_pagamento IN ('PIX', 'CARTAO', 'BOLETO')),
    CONSTRAINT ck_pagamento_status      CHECK (status IN ('PENDENTE', 'APROVADO', 'RECUSADO')),
    -- pagamento aprovado precisa ter data de confirmação
    CONSTRAINT ck_pagamento_confirmacao CHECK (status <> 'APROVADO' OR data_confirmacao IS NOT NULL)
);

-- ---------------------------------------------------------------------
-- CERTIFICADO — 1:1 com MATRICULA
-- ---------------------------------------------------------------------
CREATE TABLE certificado (
    id_certificado      INTEGER     GENERATED ALWAYS AS IDENTITY,
    id_matricula        INTEGER     NOT NULL,
    codigo_verificacao  UUID        NOT NULL DEFAULT gen_random_uuid(),
    data_emissao        TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT pk_certificado           PRIMARY KEY (id_certificado),
    CONSTRAINT uq_certificado_matricula UNIQUE (id_matricula),
    CONSTRAINT uq_certificado_codigo    UNIQUE (codigo_verificacao)
);

-- ---------------------------------------------------------------------
-- AVALIACAO_CURSO — 1:1 com MATRICULA
-- ---------------------------------------------------------------------
CREATE TABLE avaliacao_curso (
    id_avaliacao    INTEGER       GENERATED ALWAYS AS IDENTITY,
    id_matricula    INTEGER       NOT NULL,
    nota            SMALLINT      NOT NULL,
    comentario      VARCHAR(1000),
    data_avaliacao  TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT pk_avaliacao_curso           PRIMARY KEY (id_avaliacao),
    CONSTRAINT uq_avaliacao_curso_matricula UNIQUE (id_matricula),
    CONSTRAINT ck_avaliacao_curso_nota      CHECK (nota BETWEEN 1 AND 5)
);

-- ---------------------------------------------------------------------
-- Comentários no catálogo do banco (aparecem no pgAdmin/DBeaver)
-- ---------------------------------------------------------------------
COMMENT ON TABLE usuario                IS 'Pessoas com conta na plataforma (aluno, instrutor e/ou administrador)';
COMMENT ON TABLE aluno                  IS 'Especialização de usuario: quem estuda';
COMMENT ON TABLE instrutor              IS 'Especialização de usuario: quem cria e ministra cursos';
COMMENT ON TABLE categoria              IS 'Classificação dos cursos no catálogo';
COMMENT ON TABLE curso                  IS 'Curso livre vendido pela plataforma';
COMMENT ON TABLE modulo                 IS 'Divisão do conteúdo de um curso';
COMMENT ON TABLE aula                   IS 'Unidade de conteúdo e de medida do progresso';
COMMENT ON TABLE material               IS 'Arquivos e links de apoio de uma aula';
COMMENT ON TABLE questionario           IS 'Atividade avaliativa de um módulo';
COMMENT ON TABLE matricula              IS 'Vínculo aluno x curso; centro do modelo';
COMMENT ON TABLE progresso_aula         IS 'Aulas concluídas em cada matrícula';
COMMENT ON TABLE tentativa_questionario IS 'Tentativas e notas dos questionários';
COMMENT ON TABLE pagamento              IS 'Pagamentos das matrículas';
COMMENT ON TABLE certificado            IS 'Certificados de conclusão';
COMMENT ON TABLE avaliacao_curso        IS 'Avaliação (1 a 5) e comentário do aluno sobre o curso';

COMMENT ON COLUMN usuario.senha_hash       IS 'Hash bcrypt da senha; a senha em texto nunca é armazenada';
COMMENT ON COLUMN usuario.cpf              IS 'Somente dígitos; opcional por minimização de dados (LGPD)';
COMMENT ON COLUMN curso.preco              IS 'Preço atual em reais; 0 = curso gratuito';
COMMENT ON COLUMN curso.carga_horaria      IS 'Horas informadas no certificado';
COMMENT ON COLUMN pagamento.valor          IS 'Valor cobrado no momento da compra (histórico)';
COMMENT ON COLUMN certificado.codigo_verificacao IS 'Código público para validar a autenticidade do certificado';
