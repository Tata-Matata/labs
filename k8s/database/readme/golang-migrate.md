## Install CLI

```
curl -L https://github.com/golang-migrate/migrate/releases/latest/download/migrate.linux-amd64.tar.gz | tar xz
sudo mv migrate /usr/local/bin/migrate
migrate -version
```

## Verify Docker PostgreSQL:

```
cd local-db
docker compose up -d
docker compose ps
```

## From the repository root, apply every migration:

```
migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  up
```

## Check migration status:

```
migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  version
```

## Create another migration

```
migrate create \
  -ext sql \
  -dir db/migrations \
  -seq \
  add_lab_category
```

This creates files such as:

```
db/migrations/000003_add_lab_category.up.sql
db/migrations/000003_add_lab_category.down.sql
```

#### Write **forward SQL** in the `.up.sql` file:

```
ALTER TABLE labs
ADD COLUMN category TEXT;
```

#### Write **rollback SQL** in the .down.sql file:

```
ALTER TABLE labs
DROP COLUMN category;
```

#### Apply it:

```
migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  up
```

#### Migrate one step down:

```
migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  down 1
```

## Reset a development database

```
migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  down
```

```
migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  up
```


## Use down with caution

Be careful: down without a count may remove every migration. Never use that against production.

## Recommended local workflow

1. Start PostgreSQL.
2. Apply migrations.
3. Start the Go server.
4. Start Angular.


```
cd local-db
docker compose up -d

cd ..
migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  up
```

## Connecting to CNPG

### Get CNPG’s generated DSN:

```
kubectl get secret labs-postgres-app \
  --namespace labs \
  -o jsonpath='{.data.uri}' |
  base64 -d
echo
```

### Port-forward PostgreSQL:

```
kubectl port-forward \
  --namespace labs \
  service/labs-postgres-rw \
  5432:5432
```

### Migrate

In another terminal:

```
migrate \
  -path db/migrations \
  -database "postgres://labs:PASSWORD@localhost:5432/labs?sslmode=require" \
  up
```


Replace PASSWORD with the password returned by the generated CNPG Secret. CNPG-generated URIs may specify TLS settings, so use the URI exactly if TLS works through port-forwarding.


## What is up and down (forward and backward)?

golang-migrate uses migration pairs to move a database schema forward or backward.

### UP 

The .up.sql file describes the change to apply.

**000001_create_labs.up.sql**:

```
CREATE TABLE IF NOT EXISTS labs (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  instructions TEXT NOT NULL
);
```

#### To run it

```
migrate \
  -path db/migrations \
  -database "$DB_URL" \
  up
```
runs up migrations in ascending version order:

```
1 -> 000001
2 -> 000002
```

Each migration is wrapped in a transaction and recorded in the database’s **schema_migrations table**.


### DOWN

The **.down.sql** file describes how to **reverse** the corresponding migration.

000001_create_labs.down.sql:

```
DROP TABLE IF EXISTS labs;
```

#### To run it

```
migrate \
  -path db/migrations \
  -database "$DB_URL" \
  down 1
```

runs the down migration **for the latest applied version**:

```
2 -> 1
1 -> 0
```
**down without a count rolls back every migration.**


### Expected migration structure

```
000001_create_labs.up.sql
000001_create_labs.down.sql

000002_seed_labs.up.sql
000002_seed_labs.down.sql
```

The numbers must match. golang-migrate associates the pair by that version number.

### Rules


1. Never edit an applied migration.
2. Add a new migration for later schema changes.
3. Every .up.sql should have a matching .down.sql.
4. Down migrations must undo exactly what the corresponding up migration changed.
5. Down migrations should be treated cautiously in production.
6. Seed data may be migration data, but rollback logic should only remove seeded values.

### Example

```
-- 000002_seed_labs.down.sql
DELETE FROM labs
WHERE id IN (...);
```

##### Current migration sequence

```
Migration 1
  up: create labs table
  down: drop labs table

Migration 2
  up: insert initial labs
  down: delete initial labs
```

#### Development

Reset and recreate the local database:

```
migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  down

migrate \
  -path db/migrations \
  -database "postgres://labs:labs@localhost:5432/labs?sslmode=disable" \
  up
```
**down without a count rolls back every migration.**

### Production
For production, prefer:

- Applying migrations automatically during controlled deployments
- Backing up before risky migrations
- Testing every up/down pair
- Avoiding destructive down migrations
- Using forward-only migrations when rollbacks are impractical
- The database is also protected against duplicate application: **golang-migrate checks the current schema_migrations.version and only applies missing migrations.**

Which means - if we run 


```
migrate \
  -path db/migrations \
  -database "$DB_URL" \
  up
```

it will only apply those sql scripts under db/migrations that haven't been applied before, not all of them

### Dirty state

If golang-migrate was interrupted or a migration failed, it may mark the database `dirty=true`.

Check:

```
migrate \
  -path db/migrations \
  -database "$DB_URL" \
  version
```


If the database becomes dirty, do not blindly use:

```
migrate force
```

First **repair** the partial migration **manually**, verify the database, and then set the known applied version:

```
migrate \
  -path db/migrations \
  -database "$DB_URL" \
  force 1
```

That command does not repair SQL or apply missing changes. It only clears the migration dirty state by forcing the recorded version.

### Never modify existing and applied migrations

golang-migrate does not compare migration file contents.

If you:

- Apply 000001_create_labs.up.sql
- Later edit that .up.sql
- Run up again

**golang-migrate will not detect or reapply the change.**

The migration remains "applied" based on version, so never modify an applied migration. Create a new migration for the change.