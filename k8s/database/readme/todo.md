## CI pattern

1. Start an empty PostgreSQL container.
2. Run all golang-migrate migrations.
3. Generate pg_dump --schema-only.
4. Compare or publish that dump.
5. Run migration tests for the up and down paths.
6. Run schema and data integrity tests.