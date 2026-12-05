# Local PostgreSQL

This directory provides a local PostgreSQL instance for development.

## Start the database

The schema and seed data are maintained as versioned migrations in `db/migrations`. The Compose setup starts PostgreSQL, waits for it to become healthy, and then runs the pending migrations with `migrate/migrate`.

```bash
cd local-db
docker compose up -d
```

This starts Postgres on `localhost:5432`:

- user: `labs`
- password: `labs`
- database: `labs`

Use this connection string from another local process:

```text
postgres://labs:labs@localhost:5432/labs?sslmode=disable
```

Check the one-off migration container if the schema is missing:

```bash
docker compose logs migrate
```

## Apply new migrations

After adding a migration under `db/migrations`, run:

```bash
docker compose up migrate
```

`migrate` records applied versions in the database, so re-running it only applies pending migrations.

## Reset the database

To remove all local data and replay the migrations from scratch:

```bash
docker compose down -v
docker compose up -d
```

The `down -v` command deletes the `labs_pgdata` volume. Use it only when the local database data can be discarded.


## Docker Compose file explained

### `postgres` service

```yaml
services:
```

`services` is the list of containers that Compose can create.

```yaml
  postgres:
```

This begins a service named `postgres`. Other services can use this name to
connect to it inside the Compose network.

```yaml
    restart: unless-stopped
```

Docker restarts this container automatically if it stops, except when it was
manually stopped.

```yaml
    environment:
```

This starts the list of environment variables passed into the PostgreSQL
container.

```yaml
      POSTGRES_USER: labs
```

This creates the PostgreSQL user named `labs`.

```yaml
      POSTGRES_PASSWORD: labs
```

This sets that user's password to `labs`. These credentials are suitable only
for local development, not production.

```yaml
      POSTGRES_DB: labs
```

This creates a database named `labs` when PostgreSQL starts with an empty data
volume.

```yaml
    ports:
```

This starts the list of ports exposed from the container to the computer.

```yaml
      - "5432:5432"
```

The first `5432` is the port on your computer; the second is the port inside
the container. Applications running locally connect to `localhost:5432`.

```yaml
    volumes:
```

This starts the list of storage mounted into the container.

```yaml
      - labs_pgdata:/var/lib/postgresql/data
```

`labs_pgdata` is a named Docker volume, and `/var/lib/postgresql/data` is where
PostgreSQL stores its files. The volume preserves the database when the
container is recreated.

```yaml
    healthcheck:
```

This tells Docker how to verify that PostgreSQL is ready to accept connections.

```yaml
      test: ["CMD-SHELL", "pg_isready -U labs -d labs"]
```

Docker runs the PostgreSQL `pg_isready` command inside the container. It checks
the `labs` database using the `labs` user.

```yaml
      interval: 5s
```

Docker runs the health check every five seconds.

```yaml
      timeout: 5s
```

Each health-check attempt is allowed to run for five seconds.

```yaml
      retries: 10
```

PostgreSQL is considered unhealthy after 10 failed checks.

### `migrate` service

```yaml
  migrate:
```

This begins a second service. It is a short-lived container that applies
database migrations and then exits.

```yaml
    image: migrate/migrate:v4.18.3
```

The container uses the `migrate` tool, version `v4.18.3`.

```yaml
    depends_on:
```

This defines which other service must be ready first.

```yaml
      postgres:
```

The `migrate` service depends on the `postgres` service.

```yaml
        condition: service_healthy
```

Compose waits until the PostgreSQL health check passes before starting
migration.

```yaml
    command:
```

This overrides the command executed by the migration image.

```yaml
      - "-path"
      - "/migrations"
```

These two entries tell the migration tool to read SQL files from the
`/migrations` directory inside its container.

```yaml
      - "-database"
      - "postgres://labs:labs@postgres:5432/labs?sslmode=disable"
```

These entries provide the database connection:

- `labs:labs` means user `labs` with password `labs`
- `postgres` is the Compose service name and works as its internal hostname
- `5432` is PostgreSQL's container port
- the final `labs` is the database name
- `sslmode=disable` is used because SSL is not configured for this local setup

```yaml
      - "up"
```

This tells the migration tool to apply all pending migrations.

```yaml
    volumes:
```

This starts the storage mounts for the migration container.

```yaml
      - ../db/migrations:/migrations:ro
```

The repository's `db/migrations` directory is mounted at `/migrations` inside
the container. `ro` makes it read-only, so the container cannot modify the SQL
files.

### Shared volumes

```yaml
volumes:
```

This is the top-level section that declares named Docker volumes.

```yaml
  labs_pgdata:
```

This creates the persistent `labs_pgdata` volume used by the `postgres`
service. Running `docker compose down` keeps it, while
`docker compose down -v` deletes it.

The volume's data exists on the host, outside the PostgreSQL container, but
its host directory is managed by Docker rather than explicitly specified in
the Compose file. You can inspect the managed host path with:

```bash
docker volume inspect local-db_labs_pgdata
```

This differs from the migration bind mount:

```yaml
- ../db/migrations:/migrations:ro
```

Here, `../db/migrations` is an explicit host directory mapped to
`/migrations` inside the container. The named `labs_pgdata` volume and this
bind mount both store data outside the container, but only the bind mount
specifies an easily recognizable host path in the Compose file.

## Keep the migration image consistent

The local Compose setup and the Kubernetes migration Job both specify the
`migrate/migrate` image separately. Before changing its version, update it in
both locations:

- `local-db/docker-compose.yml`
- `k8s/database/migration-job.yaml`

From the repository root, verify that the versions match:

```bash
bash .github/scripts/check-migration-image.sh
```

CI runs this same check. It fails if one manifest still uses the old version,
preventing the build from continuing until both locations match.
