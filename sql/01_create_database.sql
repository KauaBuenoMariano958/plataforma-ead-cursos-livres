-- =====================================================================
-- Plataforma EaD — Cursos Livres | Grupo CaroninhaGold
-- 01_create_database.sql
-- Cria o banco de dados do projeto.
-- Executar conectado ao banco padrão "postgres":
--   psql -U postgres -f sql/01_create_database.sql
-- =====================================================================

CREATE DATABASE plataforma_ead
    WITH ENCODING = 'UTF8'
         TEMPLATE = template0;

COMMENT ON DATABASE plataforma_ead IS 'Plataforma EaD de Cursos Livres — projeto de Banco de Dados (ADS)';

-- Fuso horário padrão das sessões neste banco. As colunas TIMESTAMPTZ
-- guardam o instante em UTC; esta configuração só define como as datas
-- são exibidas e interpretadas (horário de Brasília).
ALTER DATABASE plataforma_ead SET timezone TO 'America/Sao_Paulo';
