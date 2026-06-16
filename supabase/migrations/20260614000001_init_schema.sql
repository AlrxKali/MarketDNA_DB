-- MarketDNA initial schema.
-- source of truth for schema. Row-level security isolates data per user.

-- ---------------------------------------------------------------------------
-- backtests: one row per submitted backtest or walk-forward job.
-- The `config` column is a serialized alphaforge.config.BacktestConfig, which
-- makes every run fully reproducible from its row.
-- ---------------------------------------------------------------------------
create table if not exists public.backtests (
    id            uuid primary key default gen_random_uuid(),
    user_id       uuid not null references auth.users (id) on delete cascade,
    name          text not null default 'untitled',
    kind          text not null default 'single'
                       check (kind in ('single', 'walk_forward')),
    config        jsonb not null,
    options       jsonb not null default '{}'::jsonb,
    status        text not null default 'queued'
                       check (status in ('queued', 'running', 'succeeded', 'failed', 'canceled')),
    error         text,
    metrics       jsonb,
    artifact_path text,
    created_at    timestamptz not null default now(),
    updated_at    timestamptz not null default now(),
    started_at    timestamptz,
    finished_at   timestamptz
);

create index if not exists backtests_user_created_idx
    on public.backtests (user_id, created_at desc);
create index if not exists backtests_status_idx
    on public.backtests (status);

-- ---------------------------------------------------------------------------
-- universes: uploaded point-in-time membership files (the CSV itself lives in
-- the `universes` storage bucket. This row holds the metadata + path).
-- ---------------------------------------------------------------------------
create table if not exists public.universes (
    id           uuid primary key default gen_random_uuid(),
    user_id      uuid not null references auth.users (id) on delete cascade,
    name         text not null,
    storage_path text not null,
    n_symbols    integer,
    created_at   timestamptz not null default now()
);

create index if not exists universes_user_created_idx
    on public.universes (user_id, created_at desc);

-- ---------------------------------------------------------------------------
-- keep updated_at fresh on backtests
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
    new.updated_at = now();
    return new;
end;
$$;

drop trigger if exists backtests_set_updated_at on public.backtests;
create trigger backtests_set_updated_at
    before update on public.backtests
    for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Row-level security: a user can only see and mutate their own rows.
-- The worker uses the service-role key, which bypasses RLS.
-- ---------------------------------------------------------------------------
alter table public.backtests enable row level security;
alter table public.universes enable row level security;

drop policy if exists "own backtests" on public.backtests;
create policy "own backtests" on public.backtests
    for all
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

drop policy if exists "own universes" on public.universes;
create policy "own universes" on public.universes
    for all
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- Role grants. Tables made by a raw migration are not auto-granted to the
-- Supabase roles (the dashboard does this for you). service_role bypasses RLS
-- and needs full access. Authenticated is still governed by the RLS above.
-- ---------------------------------------------------------------------------
grant usage on schema public to anon, authenticated, service_role;

grant all privileges on public.backtests to service_role;
grant all privileges on public.universes to service_role;

grant select, insert, update, delete on public.backtests to authenticated;
grant select, insert, update, delete on public.universes to authenticated;

-- ---------------------------------------------------------------------------
-- Private storage buckets for artifacts (tearsheets) and uploaded universes.
-- Access goes through the API via signed URLs. The worker (service role) writes.
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
    values ('reports', 'reports', false)
    on conflict (id) do nothing;

insert into storage.buckets (id, name, public)
    values ('universes', 'universes', false)
    on conflict (id) do nothing;
