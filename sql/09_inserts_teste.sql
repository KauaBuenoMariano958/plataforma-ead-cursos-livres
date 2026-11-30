-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 09_inserts_teste.sql
-- Dados fictícios para testar e demonstrar o banco.
--
-- IMPORTANTE: executar em um banco recém-criado (scripts 01 a 03, e 04 a 07 se existirem), pois
-- os comentários indicam os ids gerados pelas colunas IDENTITY (1, 2, 3...).
--
-- A ordem dos comandos segue o fluxo real da plataforma e respeita as
-- regras de negócio da Entrega 5:
--   curso nasce em RASCUNHO -> recebe conteúdo -> é PUBLICADO
--   matrícula nasce PENDENTE -> pagamento aprovado -> ATIVA (curso gratuito já nasce ATIVA)
--   aulas concluídas + questionários aprovados -> CONCLUIDA -> certificado
-- =====================================================================

BEGIN;

-- ---------------------------------------------------------------------
-- USUÁRIOS (senha de todos: Senha@123, gravada como hash bcrypt)
-- ---------------------------------------------------------------------
INSERT INTO usuario (nome, email, cpf, senha_hash, telefone, administrador, data_cadastro) VALUES
 ('Carla Nogueira',    'carla.nogueira@ead.com',  '11122233344', crypt('Senha@123', gen_salt('bf', 8)), '(11) 98888-0001', TRUE,  '2026-08-01 09:00-03'), -- 1 admin
 ('Rui Lima',          'rui.lima@ead.com',        '22233344455', crypt('Senha@123', gen_salt('bf', 8)), '(11) 98888-0002', FALSE, '2026-08-05 10:00-03'), -- 2 instrutor
 ('Bia Melo',          'bia.melo@ead.com',        '33344455566', crypt('Senha@123', gen_salt('bf', 8)), '(21) 98888-0003', FALSE, '2026-08-06 14:30-03'), -- 3 instrutora e aluna
 ('Diego Santos',      'diego.santos@ead.com',    '44455566677', crypt('Senha@123', gen_salt('bf', 8)), NULL,              FALSE, '2026-08-10 08:15-03'), -- 4 instrutor
 ('Ana Souza',         'ana.souza@email.com',     '55566677788', crypt('Senha@123', gen_salt('bf', 8)), '(11) 97777-0005', FALSE, '2026-09-20 19:00-03'), -- 5 aluna
 ('Caio Reis',         'caio.reis@email.com',     '66677788899', crypt('Senha@123', gen_salt('bf', 8)), '(21) 97777-0006', FALSE, '2026-09-22 20:10-03'), -- 6 aluno
 ('Fernanda Alves',    'fernanda.alves@email.com', NULL,         crypt('Senha@123', gen_salt('bf', 8)), NULL,              FALSE, '2026-09-25 11:45-03'), -- 7 aluna (sem CPF: só cursos gratuitos)
 ('Gustavo Pereira',   'gustavo.pereira@email.com','77788899900', crypt('Senha@123', gen_salt('bf', 8)), '(31) 97777-0008', FALSE, '2026-10-01 07:30-03'), -- 8 aluno
 ('Helena Costa',      'helena.costa@email.com',   NULL,         crypt('Senha@123', gen_salt('bf', 8)), NULL,              FALSE, '2026-10-03 16:00-03'), -- 9 aluna menor de idade
 ('Igor Martins',      'igor.martins@email.com',  '88899900011', crypt('Senha@123', gen_salt('bf', 8)), '(41) 97777-0010', FALSE, '2026-10-04 21:20-03'), -- 10 aluno
 ('Julia Rocha',       'julia.rocha@email.com',   '99900011122', crypt('Senha@123', gen_salt('bf', 8)), '(51) 97777-0011', FALSE, '2026-10-08 13:05-03'); -- 11 aluna

INSERT INTO instrutor (id_usuario, area_atuacao, biografia) VALUES
 (2, 'Banco de Dados',  'DBA há 12 anos, especialista em PostgreSQL e modelagem de dados.'),
 (3, 'Programação',     'Desenvolvedora Python e professora de lógica de programação.'),
 (4, 'Produtividade',   'Consultor de planilhas e automação de escritório.');

INSERT INTO aluno (id_usuario, data_nascimento, escolaridade) VALUES
 (3,  '1990-04-12', 'POS_GRADUACAO'),  -- Bia também é aluna (especialização sobreposta)
 (5,  '1998-07-30', 'SUPERIOR'),
 (6,  '2001-02-14', 'MEDIO'),
 (7,  '1995-11-03', 'SUPERIOR'),
 (8,  '1987-05-21', 'MEDIO'),
 (9,  '2010-09-09', 'FUNDAMENTAL'),    -- menor de idade (LGPD art. 14)
 (10, '1999-12-01', 'SUPERIOR'),
 (11, '2003-03-17', NULL);

-- ---------------------------------------------------------------------
-- CATEGORIAS
-- ---------------------------------------------------------------------
INSERT INTO categoria (nome, descricao) VALUES
 ('Banco de Dados', 'Modelagem, SQL e administração de bancos de dados'),   -- 1
 ('Programação',    'Lógica e linguagens de programação'),                  -- 2
 ('Produtividade',  'Ferramentas de escritório e organização'),             -- 3
 ('Design',         'Design gráfico e de interfaces');                      -- 4 (ainda sem cursos)

-- ---------------------------------------------------------------------
-- CURSOS (todos nascem em RASCUNHO)
-- ---------------------------------------------------------------------
INSERT INTO curso (id_instrutor, id_categoria, titulo, descricao, preco, carga_horaria, nivel, data_criacao) VALUES
 (2, 1, 'SQL do Zero ao Avançado',
        'Aprenda SQL com PostgreSQL: consultas, junções, agregações e subconsultas.', 99.90, 20, 'INICIANTE',     '2026-09-01 10:00-03'), -- 1
 (3, 2, 'Python para Iniciantes',
        'Primeiros passos em Python: variáveis, decisões, laços e funções.',          0.00, 12, 'INICIANTE',     '2026-09-02 10:00-03'), -- 2 gratuito
 (4, 3, 'Excel para o Mercado de Trabalho',
        'Fórmulas, tabelas dinâmicas e gráficos para o dia a dia profissional.',     49.90, 10, 'INICIANTE',     '2026-09-03 10:00-03'), -- 3
 (2, 1, 'Modelagem de Dados na Prática',
        'Do MER ao modelo físico, com normalização e estudos de caso.',             149.90, 30, 'INTERMEDIARIO', '2026-11-10 10:00-03'), -- 4 continua em rascunho
 (3, 2, 'Introdução ao Git',
        'Versionamento de código com Git e GitHub.',                                 29.90,  6, 'INICIANTE',     '2026-09-04 10:00-03'); -- 5 será arquivado

-- ---------------------------------------------------------------------
-- MÓDULOS
-- ---------------------------------------------------------------------
INSERT INTO modulo (id_curso, titulo, descricao, ordem) VALUES
 (1, 'Fundamentos de SQL',        'SELECT, filtros e ordenação',               1), -- 1
 (1, 'Consultas com várias tabelas', 'JOIN, GROUP BY e subconsultas',          2), -- 2
 (2, 'Começando com Python',      'Instalação, variáveis e tipos',             1), -- 3
 (2, 'Controle de fluxo',         'Decisões, laços e funções',                 2), -- 4
 (3, 'Fórmulas essenciais',       'SOMA, SE, PROCV e afins',                   1), -- 5
 (3, 'Análise de dados',          'Tabelas dinâmicas e gráficos',              2), -- 6
 (4, 'Modelo conceitual',         'Entidades, atributos e relacionamentos',    1), -- 7
 (5, 'Git básico',                'Commits, branches e GitHub',                1); -- 8

-- ---------------------------------------------------------------------
-- AULAS
-- ---------------------------------------------------------------------
INSERT INTO aula (id_modulo, titulo, tipo, url_conteudo, duracao_minutos, ordem) VALUES
 (1, 'O que é um banco de dados',      'VIDEO', 'https://videos.ead.com/sql/01', 12, 1), -- 1
 (1, 'Primeiro SELECT',                'VIDEO', 'https://videos.ead.com/sql/02', 18, 2), -- 2
 (1, 'Filtrando com WHERE',            'VIDEO', 'https://videos.ead.com/sql/03', 20, 3), -- 3
 (2, 'INNER JOIN e LEFT JOIN',         'VIDEO', 'https://videos.ead.com/sql/04', 25, 1), -- 4
 (2, 'Agrupando com GROUP BY',         'VIDEO', 'https://videos.ead.com/sql/05', 22, 2), -- 5
 (2, 'Subconsultas',                   'TEXTO', 'https://ead.com/textos/sql/06', 15, 3), -- 6
 (3, 'Instalando o Python',            'VIDEO', 'https://videos.ead.com/py/01',  10, 1), -- 7
 (3, 'Variáveis e tipos',              'VIDEO', 'https://videos.ead.com/py/02',  16, 2), -- 8
 (4, 'If, elif e else',                'VIDEO', 'https://videos.ead.com/py/03',  14, 1), -- 9
 (4, 'Laços for e while',              'VIDEO', 'https://videos.ead.com/py/04',  19, 2), -- 10
 (5, 'SOMA, MÉDIA e SE',               'VIDEO', 'https://videos.ead.com/xl/01',  15, 1), -- 11
 (5, 'PROCV e PROCX',                  'VIDEO', 'https://videos.ead.com/xl/02',  21, 2), -- 12
 (6, 'Tabelas dinâmicas',              'VIDEO', 'https://videos.ead.com/xl/03',  24, 1), -- 13
 (6, 'Gráficos que comunicam',         'TEXTO', 'https://ead.com/textos/xl/04',  12, 2), -- 14
 (7, 'Entidades e atributos',          'VIDEO', 'https://videos.ead.com/md/01',  20, 1), -- 15
 (7, 'Cardinalidades',                 'VIDEO', 'https://videos.ead.com/md/02',  22, 2), -- 16
 (8, 'Primeiro commit',                'VIDEO', 'https://videos.ead.com/git/01', 13, 1), -- 17
 (8, 'Branches e merge',               'VIDEO', 'https://videos.ead.com/git/02', 17, 2); -- 18

-- ---------------------------------------------------------------------
-- MATERIAIS
-- ---------------------------------------------------------------------
INSERT INTO material (id_aula, titulo, tipo, url) VALUES
 (1,  'Apostila — Introdução a BD',  'PDF',     'https://arquivos.ead.com/sql/apostila-01.pdf'),
 (4,  'Resumo de JOINs',             'PDF',     'https://arquivos.ead.com/sql/joins.pdf'),
 (5,  'Documentação do GROUP BY',    'LINK',    'https://www.postgresql.org/docs/16/queries-table-expressions.html'),
 (7,  'Site oficial do Python',      'LINK',    'https://www.python.org/downloads/'),
 (11, 'Planilha de exercícios',      'ARQUIVO', 'https://arquivos.ead.com/xl/exercicios-01.xlsx'),
 (13, 'Guia de tabelas dinâmicas',   'PDF',     'https://arquivos.ead.com/xl/tabelas-dinamicas.pdf');

-- ---------------------------------------------------------------------
-- QUESTIONÁRIOS
-- ---------------------------------------------------------------------
INSERT INTO questionario (id_modulo, titulo, nota_minima) VALUES
 (1, 'Avaliação — Fundamentos de SQL',   6.00), -- 1
 (2, 'Avaliação — Consultas avançadas',  7.00), -- 2
 (4, 'Avaliação — Controle de fluxo',    6.00); -- 3

-- ---------------------------------------------------------------------
-- PUBLICAÇÃO dos cursos 1, 2, 3 e 5 (o curso 4 continua em rascunho)
-- ---------------------------------------------------------------------
UPDATE curso SET status = 'PUBLICADO', data_publicacao = '2026-09-15 09:00-03' WHERE id_curso IN (1, 2, 3, 5);

-- ---------------------------------------------------------------------
-- MATRÍCULAS (nascem PENDENTE; com os triggers, curso gratuito já nasce ATIVA)
-- ---------------------------------------------------------------------
INSERT INTO matricula (id_aluno, id_curso, data_matricula) VALUES
 (5,  1, '2026-10-01 20:00-03'), -- 1 Ana     - SQL (pago)     -> vai concluir
 (5,  2, '2026-10-02 20:30-03'), -- 2 Ana     - Python (grátis)
 (6,  1, '2026-10-05 19:00-03'), -- 3 Caio    - SQL (cartão recusado, depois PIX)
 (7,  2, '2026-10-06 10:00-03'), -- 4 Fernanda- Python (grátis) -> vai concluir
 (8,  3, '2026-10-10 08:00-03'), -- 5 Gustavo - Excel (boleto pendente)
 (9,  2, '2026-10-12 15:00-03'), -- 6 Helena  - Python (grátis)
 (10, 3, '2026-10-15 22:00-03'); -- 7 Igor    - Excel -> vai cancelar

-- PAGAMENTOS (valor registrado no momento da compra)
INSERT INTO pagamento (id_matricula, valor, forma_pagamento, status, data_criacao, data_confirmacao) VALUES
 (1, 99.90, 'PIX',    'APROVADO', '2026-10-01 20:01-03', '2026-10-01 20:02-03'),
 (3, 99.90, 'CARTAO', 'RECUSADO', '2026-10-05 19:01-03', NULL),
 (3, 99.90, 'PIX',    'APROVADO', '2026-10-05 19:10-03', '2026-10-05 19:11-03'),
 (5, 49.90, 'BOLETO', 'PENDENTE', '2026-10-10 08:01-03', NULL),
 (7, 49.90, 'PIX',    'APROVADO', '2026-10-15 22:01-03', '2026-10-15 22:02-03');

-- Ativação: cursos gratuitos (2, 4, 6) e pagos com pagamento aprovado (1, 3, 7).
-- A matrícula 5 continua PENDENTE (boleto não pago).
-- Com os triggers da Entrega 5 (scripts 04 a 07) isso já aconteceu sozinho
-- (RN-06) e o UPDATE abaixo não altera nenhuma linha. Sem os triggers
-- (somente scripts 01 a 03), é ele que faz a ativação.
UPDATE matricula SET status = 'ATIVA' WHERE id_matricula IN (1, 2, 3, 4, 6, 7) AND status = 'PENDENTE';

-- Igor cancela a matrícula 7 (o pagamento continua registrado no histórico)
UPDATE matricula SET status = 'CANCELADA' WHERE id_matricula = 7;

-- Novas matrículas
INSERT INTO matricula (id_aluno, id_curso, data_matricula) VALUES
 (10, 3, '2026-10-20 21:00-03'), -- 8  Igor  - Excel (REMATRÍCULA após cancelar a 7) -> vai concluir
 (3,  1, '2026-10-22 18:00-03'), -- 9  Bia   - SQL (instrutora estudando curso de outro instrutor)
 (11, 5, '2026-10-25 12:00-03'); -- 10 Julia - Git

INSERT INTO pagamento (id_matricula, valor, forma_pagamento, status, data_criacao, data_confirmacao) VALUES
 (8,  49.90, 'CARTAO', 'APROVADO', '2026-10-20 21:01-03', '2026-10-20 21:01-03'),
 (9,  99.90, 'CARTAO', 'APROVADO', '2026-10-22 18:01-03', '2026-10-22 18:02-03'),
 (10, 29.90, 'PIX',    'APROVADO', '2026-10-25 12:01-03', '2026-11-01 09:00-03');

UPDATE matricula SET status = 'ATIVA' WHERE id_matricula IN (8, 9, 10) AND status = 'PENDENTE';

-- ---------------------------------------------------------------------
-- PROGRESSO (aulas concluídas)
-- ---------------------------------------------------------------------
INSERT INTO progresso_aula (id_matricula, id_aula, data_conclusao) VALUES
 -- Ana no SQL: todas as 6 aulas
 (1, 1, '2026-10-02 21:00-03'), (1, 2, '2026-10-03 21:00-03'), (1, 3, '2026-10-04 21:00-03'),
 (1, 4, '2026-10-08 21:00-03'), (1, 5, '2026-10-09 21:00-03'), (1, 6, '2026-10-10 21:00-03'),
 -- Ana no Python: 2 de 4
 (2, 7, '2026-10-03 20:00-03'), (2, 8, '2026-10-04 20:00-03'),
 -- Caio no SQL: 3 de 6
 (3, 1, '2026-10-06 19:00-03'), (3, 2, '2026-10-07 19:00-03'), (3, 3, '2026-10-08 19:00-03'),
 -- Fernanda no Python: todas as 4
 (4, 7, '2026-10-06 11:00-03'), (4, 8, '2026-10-07 11:00-03'), (4, 9, '2026-10-08 11:00-03'), (4, 10, '2026-10-09 11:00-03'),
 -- Helena no Python: 1 de 4
 (6, 7, '2026-10-13 16:00-03'),
 -- Igor no Excel (rematrícula): todas as 4
 (8, 11, '2026-10-21 21:00-03'), (8, 12, '2026-10-22 21:00-03'), (8, 13, '2026-10-23 21:00-03'), (8, 14, '2026-10-24 21:00-03'),
 -- Bia no SQL: 1 de 6
 (9, 1, '2026-10-23 18:30-03'),
 -- Julia no Git: 2 de 2
 (10, 17, '2026-11-02 12:30-03'), (10, 18, '2026-11-03 12:30-03');

-- ---------------------------------------------------------------------
-- TENTATIVAS NOS QUESTIONÁRIOS
-- ---------------------------------------------------------------------
INSERT INTO tentativa_questionario (id_matricula, id_questionario, nota, data_tentativa) VALUES
 (1, 1, 7.50, '2026-10-04 21:30-03'),  -- Ana aprovada (mín. 6)
 (1, 2, 5.00, '2026-10-10 21:30-03'),  -- Ana reprovada (mín. 7)...
 (1, 2, 8.00, '2026-10-11 20:00-03'),  -- ...e aprovada na 2ª tentativa
 (3, 1, 6.00, '2026-10-08 19:30-03'),  -- Caio aprovado no limite
 (4, 3, 9.00, '2026-10-09 11:30-03');  -- Fernanda aprovada

-- ---------------------------------------------------------------------
-- CONCLUSÕES E CERTIFICADOS
-- Matrículas 1 (Ana/SQL), 4 (Fernanda/Python) e 8 (Igor/Excel) cumpriram
-- 100% das aulas e a nota mínima de todos os questionários; por isso o
-- trigger aceita a conclusão. Os certificados só entram depois dela.
-- ---------------------------------------------------------------------
UPDATE matricula SET status = 'CONCLUIDA', data_conclusao = '2026-10-11 20:05-03' WHERE id_matricula = 1;
UPDATE matricula SET status = 'CONCLUIDA', data_conclusao = '2026-10-09 11:35-03' WHERE id_matricula = 4;
UPDATE matricula SET status = 'CONCLUIDA', data_conclusao = '2026-10-24 21:05-03' WHERE id_matricula = 8;

INSERT INTO certificado (id_matricula, data_emissao) VALUES
 (1, '2026-10-11 20:05-03'),
 (4, '2026-10-09 11:35-03'),
 (8, '2026-10-24 21:05-03');

-- ---------------------------------------------------------------------
-- AVALIAÇÕES DOS CURSOS
-- ---------------------------------------------------------------------
INSERT INTO avaliacao_curso (id_matricula, nota, comentario, data_avaliacao) VALUES
 (1,  5, 'Didática excelente, exercícios bem práticos.',        '2026-10-12 10:00-03'),
 (4,  4, 'Ótimo para quem nunca programou.',                    '2026-10-10 09:00-03'),
 (8,  3, 'Bom conteúdo, mas o áudio de algumas aulas é baixo.', '2026-10-25 08:00-03'),
 (10, 4, NULL,                                                  '2026-11-04 18:00-03');

-- ---------------------------------------------------------------------
-- ALTERAÇÕES POSTERIORES
-- ---------------------------------------------------------------------
-- Curso 5 é arquivado: sai do catálogo, mas a Julia continua com acesso.
UPDATE curso SET status = 'ARQUIVADO' WHERE id_curso = 5;

-- O preço do Excel sobe para 59,90. Os pagamentos antigos continuam
-- registrando 49,90 (RN-07: valor pago é histórico).
UPDATE curso SET preco = 59.90 WHERE id_curso = 3;

COMMIT;
