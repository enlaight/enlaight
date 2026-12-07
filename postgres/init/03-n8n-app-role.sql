-- Least-privilege login role for n8n's "Postgres account" credential.
--
-- The KB and dashboard workflows used to connect as the Postgres superuser
-- (POSTGRES_USER / "enlaight"). That turned any SQL injection into remote
-- command execution (COPY ... TO PROGRAM) and cross-database access (dblink
-- into the n8n control database, where the admin account and stored
-- credentials live). Parametrizing the queries closes the injection itself;
-- this role removes the blast radius if anything slips through again.
--
-- n8n_app is NOT a superuser, has no rights on the Django application tables,
-- and can only read/write the knowledge-base table and the pgvector tables it
-- creates itself.
--
-- Deploy step (per instance, done once in the n8n editor): point the
-- "Postgres account" credential at n8n_app instead of the superuser, and set
-- a strong password (see env.sample: N8N_APP_DB_PASSWORD).
--
-- Runs after 02-init-enlaight-schema.sql (PR #7), which creates
-- enlaight_knowledge_bases. The grant below is guarded so this file is still
-- safe to apply before that table exists.

DO $$
BEGIN
   IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'n8n_app') THEN
      CREATE ROLE n8n_app WITH LOGIN PASSWORD 'n8n_app_dev_password'
         NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS;
   END IF;
END
$$;

-- Connect to the application database and work in the public schema. CREATE is
-- kept so the LangChain PGVector node can build n8n_vectors /
-- n8n_vector_collections lazily on first ingestion (n8n_app then owns them).
GRANT CONNECT ON DATABASE enlaight_database TO n8n_app;
GRANT USAGE, CREATE ON SCHEMA public TO n8n_app;

-- DML on the knowledge-base table only (owned by the init superuser), plus
-- USAGE on its SERIAL sequence: create-kb.json inserts name/description/hash_id
-- and lets `id` default to nextval(), which fails with "permission denied for
-- sequence" without this grant. Guarded so applying this before 02 does not
-- abort database initialization.
DO $$
BEGIN
   IF to_regclass('public.enlaight_knowledge_bases') IS NOT NULL THEN
      GRANT SELECT, INSERT, UPDATE, DELETE ON public.enlaight_knowledge_bases TO n8n_app;
      GRANT USAGE ON SEQUENCE public.enlaight_knowledge_bases_id_seq TO n8n_app;
   END IF;
END
$$;

-- Tables n8n_app creates itself (the pgvector store) are owned by n8n_app, so
-- no extra grant is needed for them. Future tables it creates also default to
-- its own ownership.
