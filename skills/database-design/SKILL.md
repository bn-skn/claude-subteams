---
name: database-design
description: Guidelines for database schema design, migration management, zero-downtime migrations on live databases (PostgreSQL locks, expand/contract, SQLite rebuilds), proving migrations on a scratch database, query optimization, and SQLite configuration including WAL mode and FTS5.
---

# Database Design

## When to Apply

Use this skill when designing schemas, writing migrations, optimizing queries, or reviewing database changes. Flexible -- adapt to the specific database engine, but follow the core principles.

## Migration Management

1. ALWAYS use numbered migration files: `001-create-users.sql`, `002-add-email-index.sql`
2. Every migration MUST be reversible -- include both `up` and `down` scripts; when a step cannot be undone (dropped data), name it explicitly instead of shipping a fake `down`
3. Prove every migration on a scratch database before handing it over (see "Prove It on a Scratch Database")
4. NEVER modify an already-applied migration -- create a new one instead
5. ALWAYS back up the database before running migrations in production
6. Include migration tests that verify both `up` and `down` work correctly
7. Migration files MUST be idempotent where possible (`CREATE TABLE IF NOT EXISTS`)

## Migration File Format

Shape only -- a plain `CREATE INDEX` like below is fine for SQLite or a new/small table; on a live PostgreSQL table follow "Changing a Live Database".

```sql
-- Migration: 003-add-user-roles
-- Created: YYYY-MM-DD

-- Up
ALTER TABLE users ADD COLUMN role TEXT NOT NULL DEFAULT 'user';
CREATE INDEX idx_users_role ON users(role);

-- Down
DROP INDEX IF EXISTS idx_users_role;
ALTER TABLE users DROP COLUMN role;
```

## Changing a Live Database

Assume the table is big and busy unless you know otherwise, and assume old and new application code run at the same time during a deploy (rolling deploys, workers, cron). The danger is locks, not syntax.

### PostgreSQL

1. Start every migration file that takes a lock with `SET lock_timeout = '5s'` (plus a `statement_timeout` for short DDL -- not for `VALIDATE` or backfills, which are long by design). Use `SET LOCAL` inside a transaction; in a file without a transaction (e.g. `CONCURRENTLY`) `SET LOCAL` does nothing -- use `SET` and `RESET` at the end so it does not leak into a pooled connection. A waiting `ACCESS EXCLUSIVE` lock queues every other query on the table behind it.
2. Add a column as nullable or with a constant/non-volatile default -- instant on PG 11+. A volatile default (`random()`, `gen_random_uuid()`, `clock_timestamp()`), an identity column or a stored generated column rewrites the table.
3. Make an existing column NOT NULL in steps: `ADD CONSTRAINT c CHECK (col IS NOT NULL) NOT VALID`, then `VALIDATE CONSTRAINT c` in a separate transaction, then `SET NOT NULL` (PG 12+ skips the scan), then drop the check.
4. Add CHECK and FOREIGN KEY constraints to existing tables as `NOT VALID`, then `VALIDATE CONSTRAINT` in a separate transaction -- its own migration file if the runner wraps each file in one transaction. Locks are held until the transaction ends, so `ADD ... NOT VALID; VALIDATE` in one transaction keeps the strong lock for the whole scan.
5. Build and drop indexes with `CONCURRENTLY`. It cannot run inside a transaction -- give it its own migration file if the runner wraps files in transactions. A failed build leaves an `INVALID` index: drop it and retry. Do not rely on `IF NOT EXISTS` for concurrent indexes -- it skips the leftover invalid index and reports success; check `pg_index.indisvalid` first. For a unique constraint: `CREATE UNIQUE INDEX CONCURRENTLY`, then `ADD CONSTRAINT ... UNIQUE USING INDEX` (plain-column indexes only; an expression index such as `lower(email)` stays a unique index).
6. Type changes rewrite the table (including `int` -> `bigint`) except safe widenings (`varchar(n)` to a larger `n` or `text`). Prefer a new column plus backfill.

### SQLite

1. One writer at a time: a long migration transaction or a `CREATE INDEX` on a big table blocks every writer for its whole duration. Keep each step short; there is no `CONCURRENTLY`.
2. `ALTER TABLE` supports only `ADD COLUMN`, `RENAME COLUMN` (3.25+), `DROP COLUMN` (3.35+) and `RENAME TO`. `ADD COLUMN` cannot be `PRIMARY KEY`/`UNIQUE` or a `STORED` generated column, needs a non-NULL default when `NOT NULL`, cannot default to `CURRENT_TIMESTAMP` or an expression, and with foreign keys on a `REFERENCES` column must default to NULL; a `CHECK` on it is evaluated against existing rows. `DROP COLUMN` fails on indexed, PK, UNIQUE or FK columns and on columns used by views or triggers.
3. Anything else (change a type, add a constraint, change a foreign key) uses the documented rebuild: `PRAGMA foreign_keys=OFF` outside the transaction (inside one it is a no-op), then in one transaction create the new table, copy with ids kept, drop the old one, rename, recreate indexes/triggers/views, run `PRAGMA foreign_key_check`, commit, and turn foreign keys back on. Skipping the first step is silent data loss: with foreign keys on, `DROP TABLE` on a parent fires `ON DELETE CASCADE` and empties the children, and `foreign_key_check` still passes. `DROP TABLE` also removes the table's triggers (e.g. FTS5 sync triggers). If the migration runner wraps every migration in a transaction, a rebuild cannot be done inside it -- escalate.
4. Track applied migrations with `PRAGMA user_version` or a migrations table, never by guessing from the schema.

### Both engines

1. **Rename, drop or retype a column or table -- never in one step while old code runs.** Expand/contract: (1) add the new column or table; (2) write to both and backfill; (3) switch reads; (4) drop the old one in a later release, after every old reader is gone. State which step ships in which deploy.
2. **Backfills** run in batches by primary-key range (thousands of rows per transaction), outside the schema migration, and are resumable.
3. Say explicitly when a step is not reversible (a dropped column's data is gone) instead of shipping a fake `down`.

## Prove It on a Scratch Database

Do not hand back SQL you have not run.

1. Apply the migrations in order exactly as the runner will, on a throwaway database: a `postgres:16` container or `pg_ctl` with a temp data dir for PostgreSQL; for SQLite a copy made with `VACUUM INTO` to a fresh path (`mktemp -d`; it refuses to overwrite) over a read-only connection (a plain `cp` of a WAL database without its `-wal` file is inconsistent).
2. For a change to an existing table: apply the earlier migrations, insert representative rows, then apply yours -- and run the `down` if there is one. Made-up rows cannot reveal existing data that breaks a new UNIQUE, CHECK or NOT NULL: also run a pre-check query counting violating rows on a copy or read-only replica of real data, or say it was not run.
3. For PostgreSQL row-level security: test as the application role (`NOSUPERUSER NOBYPASSRLS`, `SET ROLE`), not as the superuser a scratch server gives you -- superusers skip RLS and the test passes for nothing. Show one tenant cannot read or insert another tenant's rows.
4. If the Squawk migration linter (`squawk-cli`) is available, lint PostgreSQL migrations and fix or justify each finding.
5. Never run any of this against a production or shared database (a read-only `VACUUM INTO` copy from it is the one allowed touch), and never stop or reconfigure a database server you did not start. If no scratch database can be started, say so and list what is untested.

## Schema Design

### Normalization

1. Start with 3NF (Third Normal Form) as the default
2. Denormalize only with measured performance evidence -- document the trade-off in an ADR
3. NEVER duplicate data across tables without a documented reason
4. Use foreign keys to enforce referential integrity

### Indexes

1. ALWAYS index foreign key columns
2. Index columns used in WHERE, JOIN, and ORDER BY clauses
3. Use composite indexes for multi-column queries (leftmost prefix rule)
4. NEVER create unused indexes -- they slow down writes
5. Review index usage periodically: drop indexes with zero reads
6. For partial matches, put the most selective column first in composite indexes

### Constraints

1. ALWAYS define NOT NULL unless the column is genuinely optional
2. Use CHECK constraints for domain validation (`CHECK (age >= 0)`)
3. Use UNIQUE constraints for natural keys (`UNIQUE (email)`)
4. Define DEFAULT values for columns with sensible defaults
5. Use foreign key constraints with appropriate ON DELETE behavior (CASCADE, SET NULL, RESTRICT)

### Naming Conventions

1. Tables: plural snake_case (`users`, `order_items`)
2. Columns: singular snake_case (`created_at`, `user_id`)
3. Indexes: `idx_<table>_<columns>` (`idx_users_email`)
4. Foreign keys: `fk_<table>_<referenced_table>` (`fk_orders_users`)
5. NEVER abbreviate column names -- clarity over brevity

## Query Optimization

1. ALWAYS use EXPLAIN (or EXPLAIN ANALYZE) to verify query plans for complex queries
2. Watch for N+1 queries -- use JOINs or batch loading instead
3. NEVER use `SELECT *` in application code -- list specific columns
4. Use LIMIT for paginated queries
5. Prefer EXISTS over IN for subqueries with large result sets
6. Use prepared statements to prevent SQL injection and improve performance

### N+1 Detection

```
Red flag pattern:
- Loop fetching related records one at a time
- Example: fetch all orders, then fetch user for each order individually

Fix:
- Use JOIN: SELECT o.*, u.name FROM orders o JOIN users u ON o.user_id = u.id
- Use batch: SELECT * FROM users WHERE id IN (...)
```

## Backup Strategy

1. ALWAYS back up before running migrations
2. Automate daily backups for production
3. Test backup restoration regularly (untested backups are not backups)
4. Store backups in a different location than the database
5. Document recovery time objective (RTO) and recovery point objective (RPO)

## SQLite-Specific Guidelines

1. Enable WAL mode for concurrent reads with writes:

```sql
PRAGMA journal_mode=WAL;
```

2. Use FTS5 for full-text search:

```sql
CREATE VIRTUAL TABLE docs_fts USING fts5(title, body, content=docs, content_rowid=id);
```

3. Set recommended PRAGMAs for production:

```sql
PRAGMA journal_mode=WAL;
PRAGMA synchronous=NORMAL;
PRAGMA foreign_keys=ON;
PRAGMA busy_timeout=5000;
PRAGMA cache_size=-20000;  -- 20MB cache
```

4. SQLite has no concurrent writes -- design around this (queue writes, batch operations)
5. Use INTEGER PRIMARY KEY for auto-increment (SQLite-specific optimization)
6. NEVER store large blobs in SQLite -- use the filesystem and store paths

## Design Checklist

1. [ ] Migration files are numbered and reversible (or the irreversible step is named)
2. [ ] Lock-taking steps set `lock_timeout`; indexes on live PostgreSQL tables use `CONCURRENTLY`
3. [ ] Renames/drops/type changes use expand/contract across releases
4. [ ] Migrations were applied on a scratch database and the output is in the report
5. [ ] Schema is at least 3NF (denormalization documented if used)
6. [ ] All foreign keys are indexed
7. [ ] NOT NULL and CHECK constraints applied where appropriate
8. [ ] Complex queries verified with EXPLAIN
9. [ ] No N+1 query patterns
10. [ ] Backup strategy documented and tested
11. [ ] SQLite PRAGMAs configured (if using SQLite)
12. [ ] Naming conventions followed consistently

## Red Flags

- Migration modifies an already-applied migration -- create a new migration instead
- SELECT * in application code -- specify columns explicitly
- Missing foreign key indexes -- add them before performance degrades
- N+1 queries in loops -- refactor to JOINs or batch loading
- No backup before migration -- always back up first
- `ALTER TABLE` on a big PostgreSQL table without `lock_timeout` -- one slow query turns it into an outage
- `CREATE INDEX` without `CONCURRENTLY` on a live PostgreSQL table
- Column renamed or dropped in the same release that stops using it -- old code still running will break
- Migration "tested" only by reading it -- run it on a scratch database
- Denormalization without documented reasoning -- add an ADR

<!-- Live-migration and scratch-database rules adapted from database-architect in davila7/claude-code-templates (MIT), rewrite of 2026-11-13. -->
