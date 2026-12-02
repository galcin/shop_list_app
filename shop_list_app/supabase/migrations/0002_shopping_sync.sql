-- Shopping list / item sync tables, mirroring the local Drift tables for
-- cross-device family sync. Run once in the Supabase SQL Editor after
-- 0001_household_invites.sql (depends on public.households and the
-- public.is_household_member() helper defined there).
--
-- Model: each local shopping list/item gets a stable UUID (`remote_id`,
-- generated client-side) the moment it's created. Sync is a periodic
-- poll-based push-then-pull (see lib/core/sync/), not Realtime, with
-- last-write-wins conflict resolution by `updated_at` and soft-delete
-- tombstones (`is_deleted`) instead of hard deletes. Local-only fields
-- (`product_id`/`category_id`, which reference the per-device product
-- catalogue by integer id) are deliberately NOT synced in this first pass —
-- only name/quantity/unit/checked/sort order travel across devices.

create table if not exists public.shopping_lists (
  remote_id uuid primary key,
  household_id uuid not null references public.households (id) on delete cascade,
  name text not null,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  is_deleted boolean not null default false
);

create table if not exists public.shopping_items (
  remote_id uuid primary key,
  list_remote_id uuid not null references public.shopping_lists (remote_id) on delete cascade,
  name text not null,
  quantity double precision not null default 1,
  unit text not null default 'pcs',
  is_checked boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  is_deleted boolean not null default false
);

create index if not exists shopping_lists_household_idx
  on public.shopping_lists (household_id);
create index if not exists shopping_items_list_idx
  on public.shopping_items (list_remote_id);

grant select, insert, update, delete on public.shopping_lists to authenticated;
grant select, insert, update, delete on public.shopping_items to authenticated;

alter table public.shopping_lists enable row level security;
alter table public.shopping_items enable row level security;

drop policy if exists "household members can access their lists" on public.shopping_lists;
create policy "household members can access their lists"
  on public.shopping_lists for all
  using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

drop policy if exists "household members can access their items" on public.shopping_items;
create policy "household members can access their items"
  on public.shopping_items for all
  using (
    exists (
      select 1 from public.shopping_lists sl
      where sl.remote_id = shopping_items.list_remote_id
        and public.is_household_member(sl.household_id)
    )
  )
  with check (
    exists (
      select 1 from public.shopping_lists sl
      where sl.remote_id = shopping_items.list_remote_id
        and public.is_household_member(sl.household_id)
    )
  );
