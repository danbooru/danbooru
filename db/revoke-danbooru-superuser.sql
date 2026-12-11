-- Used by the Docker Compose files to migrate the `danbooru` role from a superuser to a regular user.
--
-- In databases created when `danbooru` was the superuser, this renames the superuser to `postgres`,
-- and replaces it with an unprivileged `danbooru` user that owns the database. If anything fails,
-- everything is rolled back and `danbooru` stays a superuser.

\set ON_ERROR_STOP on
\pset pager off

-- The user that created the database always has ID 10.
SELECT count(*) > 0 AS is_superuser FROM pg_roles WHERE rolname = 'danbooru' AND oid = 10 \gset
\if :is_superuser
\echo Switching Danbooru to an unprivileged Postgres user.

-- Disconnect the app, so it doesn't hold any locks.
SELECT count(pg_terminate_backend(pid)) AS disconnected FROM pg_stat_activity WHERE usesysid = 10 AND backend_type = 'client backend' AND pid != pg_backend_pid();

BEGIN;

-- Give up and roll back if the app reconnects and holds a lock, rather than stalling the site. It's retried on the next start.
SET LOCAL lock_timeout = '5s';

-- Users can't rename themselves, so do it as a temporary user.
CREATE ROLE danbooru_migrate SUPERUSER;
SET SESSION AUTHORIZATION danbooru_migrate;
ALTER ROLE danbooru RENAME TO postgres;
RESET SESSION AUTHORIZATION;
DROP ROLE danbooru_migrate;

CREATE ROLE danbooru LOGIN CREATEDB;
UPDATE pg_db_role_setting SET setrole = 'danbooru'::regrole WHERE setrole = 10; -- Keep settings made with ALTER ROLE.
SELECT format('ALTER DATABASE %I OWNER TO danbooru', datname) FROM pg_database WHERE datname ~ '^danbooru' \gexec
ALTER SCHEMA public OWNER TO pg_database_owner;

-- New databases don't have this extension, and only a superuser can remove it.
DROP EXTENSION IF EXISTS pgstattuple;

-- REASSIGN OWNED doesn't work on the original superuser, so change the owner of each object. Skip objects that belong to
-- extensions, and sequences that belong to tables.
SELECT format('ALTER TABLE %s OWNER TO danbooru', oid::regclass)
FROM pg_class
WHERE relnamespace = 'public'::regnamespace AND relkind IN ('r', 'p', 'v', 'm', 'S', 'f')
  AND NOT EXISTS (SELECT 1 FROM pg_depend WHERE classid = 'pg_class'::regclass AND objid = pg_class.oid AND (deptype = 'e' OR (relkind = 'S' AND deptype IN ('a', 'i'))))
UNION ALL
SELECT format('ALTER ROUTINE %s OWNER TO danbooru', oid::regprocedure)
FROM pg_proc
WHERE pronamespace = 'public'::regnamespace
  AND NOT EXISTS (SELECT 1 FROM pg_depend WHERE classid = 'pg_proc'::regclass AND objid = pg_proc.oid AND deptype = 'e')
UNION ALL
SELECT format('ALTER OPERATOR %s OWNER TO danbooru', oid::regoperator)
FROM pg_operator
WHERE oprnamespace = 'public'::regnamespace
  AND NOT EXISTS (SELECT 1 FROM pg_depend WHERE classid = 'pg_operator'::regclass AND objid = pg_operator.oid AND deptype = 'e')
\gexec

COMMIT;

-- Drop the test databases in development, since they still belong to the old user. The tests recreate them.
SELECT format('DROP DATABASE %I WITH (FORCE)', datname) FROM pg_database WHERE datname ~ '^danbooru_test' \gexec

-- Disconnect anything that reconnected as the superuser in the meantime.
SELECT count(pg_terminate_backend(pid)) AS disconnected FROM pg_stat_activity WHERE usesysid = 10 AND backend_type = 'client backend' AND pid != pg_backend_pid();
\endif
