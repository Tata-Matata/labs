## Consolidated schema

You can inspect PostgreSQL after the migrations finish.

### List tables

```
psql "$DB_URL" -c '\dt'
```

### Describe a table

```
psql "$DB_URL" -c '\d labs'
```

### List columns

```
psql "$DB_URL" -c "
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'labs'
ORDER BY ordinal_position;
"
```

### List constraints:

```
psql "$DB_URL" -c "
SELECT conname, pg_get_constraintdef(oid)
FROM pg_constraint
WHERE conrelid = 'public.labs'::regclass;
"
```

### List indexes:

```
psql "$DB_URL" -c "
SELECT indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
ORDER BY tablename, indexname;
"
```

## Dump the entire current database structure:

```
pg_dump "$DB_URL" --schema-only --no-owner --no-privileges
```

For data and structure:

```
pg_dump "$DB_URL" --no-owner --no-privileges
```

## View migration state

```
SELECT * FROM schema_migrations;
```
Or through golang-migrate:

```
migrate \
  -path db/migrations \
  -database "$DB_URL" \
  version
```

## via CNPG and K8s

```
kubectl cnpg psql labs-postgres \
  --namespace labs \
  -- -d labs
```

This depends on the CNPG kubectl plugin being installed.

Alternatively:

```
kubectl port-forward \
  --namespace labs \
  service/labs-postgres-rw \
  5432:5432
```

Then use the generated URI:

```
migrate_uri="$(kubectl get secret labs-postgres-app -n labs -o jsonpath='{.data.uri}' | base64 -d)"
psql "$migrate_uri"
```

### dump the schema regularly and commit it only as documentation: db/schema.sql
Professional teams often maintain a generated or separately declared current-state view.

Useful options:

- pg_dump --schema-only
- pg_dump --schema-only --format=plain
- Atlas
- SchemaSpy
- DBeaver ERD
- dbdiagram.io
- PlanetScale-style schema diffs, without being database-specific

You should not use db/schema.sql to initialize or migrate the database. It can drift unless generated after every migration.

## CI pattern

1. Start an empty PostgreSQL container.
2. Run all golang-migrate migrations.
3. Generate pg_dump --schema-only.
4. Compare or publish that dump.
5. Run migration tests for the up and down paths.
6. Run schema and data integrity tests.

