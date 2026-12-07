## CI pattern

1. Start an empty PostgreSQL container.
2. Run all golang-migrate migrations.
3. Generate pg_dump --schema-only.
4. Compare or publish that dump.
5. Run migration tests for the up and down paths.
6. Run schema and data integrity tests.



Flyway or Goose vs gomigrate 

Is defined as an Argo CD PostSync hook.


pgAdmin
DBeaver
TablePlus
JetBrains DataGrip
VS Code PostgreSQL extensions


Professional teams often maintain a generated or separately declared current-state view.

Useful options:

pg_dump --schema-only
pg_dump --schema-only --format=plain
Atlas
SchemaSpy
DBeaver ERD
dbdiagram.io
PlanetScale-style schema diffs, without being database-specific


### CI approach


### Further reading

- learn proper migration design
- transactional DDL
- backward-compatible schema changes
- zero-downtime database deployments 
