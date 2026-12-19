# Database sandbox checks

Quick checks of the migrations against a plain, throwaway Postgres (no Supabase
and no Docker needed). `00_fake_supabase_auth.sql` stands in for Supabase's
`auth` schema and roles.

Each check file needs a fresh database. Load the fake auth schema, then the
migrations in order, then one check file:

```bash
createdb dw_check
psql -d dw_check -f tests/db-sandbox/00_fake_supabase_auth.sql
for f in supabase/migrations/*.sql; do psql -d dw_check -v ON_ERROR_STOP=1 -f "$f"; done
psql -d dw_check -f tests/db-sandbox/rls_checks.sql
dropdb dw_check
```

- `schema_checks.sql`: constraints, cascades, triggers. It prints the expected
  result next to each check. It was written before the RLS policies existed,
  so its check T13 expects 0 rows; with migration 003 applied, the user sees
  only their own rows instead.
- `rls_checks.sql`: user A against user B, every line should say PASS.

These are a stepping stone. Step 1.5 adds automated tests that run against the
real Supabase API.
