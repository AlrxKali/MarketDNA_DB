# MarketDNA_DB

Database and migrations for the MarketDNA / AlphaForge platform. This repo is the
**single source of truth for the schema**. It is intentionally separate from the
AlphaForge application repo so the database can evolve (and new microservices can
be added) without touching the analytics or API code.

## What lives here

- `supabase/migrations/` — versioned SQL migrations (tables, RLS, storage buckets).
- `supabase/config.toml` — local Supabase project config (`project_id = MarketDNA_DB`).

The AlphaForge API and worker connect to this database over the network using
env vars; they never define schema. See `src/alphaforge_api` in the AlphaForge
repo for the application side.

## Schema (v1)

| table | purpose |
|-------|---------|
| `backtests` | one row per backtest / walk-forward job: serialized `config`, `status`, `metrics`, `artifact_path`. Row-level security scopes rows to the owning user. |
| `universes` | metadata for uploaded point-in-time membership files (CSV stored in the `universes` bucket). |

Storage buckets `reports` (tearsheets) and `universes` (membership CSVs) are
private; access is via signed URLs minted by the API.

## Local development

The local stack runs via the Supabase CLI:

```bash
supabase start            # boots Postgres + Auth + Storage + Studio
supabase db reset         # applies all migrations from scratch
supabase status           # prints API URL + anon/service keys for the .env
```

Local endpoints (defaults): API `http://127.0.0.1:54321`, Postgres
`127.0.0.1:54322`, Studio `http://127.0.0.1:54323`.

## Adding a migration

```bash
supabase migration new <name>     # creates a timestamped SQL file
# edit it, then:
supabase db reset                 # or: supabase migration up
```
