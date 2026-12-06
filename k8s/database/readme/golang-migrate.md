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