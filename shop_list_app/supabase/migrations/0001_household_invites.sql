-- Household / family-sharing schema + Row Level Security.
--
-- Run this once in the Supabase project's SQL Editor (Dashboard → SQL Editor
-- → New query → paste → Run). Safe to re-run (uses IF NOT EXISTS / OR
-- REPLACE / DROP POLICY IF EXISTS where relevant).
--
-- Model: a user belongs to at most one household in this first cut. The
-- household creator becomes its "owner" member row. Inviting is "by email":
-- the owner (or any member) inserts a pending household_invites row for an
-- email address; no email is sent automatically by this schema (would
-- require configuring custom SMTP in Supabase Auth settings) — the invitee
-- must be told out-of-band to sign in (via the app's existing email-OTP
-- flow) with that exact email, at which point the app can show them their
-- pending invite and let them accept it (inserting their own
-- household_members row, which RLS only allows when a matching pending
-- invite exists for their verified email).

create extension if not exists pgcrypto;

create table if not exists public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.household_members (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  email text not null,
  role text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  unique (household_id, user_id)
);

create table if not exists public.household_invites (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  email text not null,
  invited_by uuid not null references auth.users (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'revoked')),
  created_at timestamptz not null default now()
);

-- Only one pending invite per (household, email) at a time.
create unique index if not exists household_invites_pending_unique
  on public.household_invites (household_id, lower(email))
  where status = 'pending';

-- Base table grants: RLS policies below only restrict *which rows* are
-- visible/writable — the `authenticated` role still needs these baseline
-- privileges on the tables/function themselves, which Supabase does not
-- grant automatically for tables created via the SQL Editor (as opposed to
-- the Table Editor UI).
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.households to authenticated;
grant select, insert, update, delete on public.household_members to authenticated;
grant select, insert, update, delete on public.household_invites to authenticated;

alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.household_invites enable row level security;

-- SECURITY DEFINER helper so the household_members SELECT policy doesn't
-- need to recursively re-check household_members RLS on itself.
create or replace function public.is_household_member(p_household_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.household_members
    where household_id = p_household_id and user_id = auth.uid()
  );
$$;

grant execute on function public.is_household_member(uuid) to authenticated;

-- ── households ──────────────────────────────────────────────────────────
drop policy if exists "members can view their household" on public.households;
create policy "members can view their household"
  on public.households for select
  using (public.is_household_member(id));

-- Needed in addition to the membership-based policy above: right after
-- creating a household, the owner's household_members row doesn't exist
-- yet, but the INSERT's `.select()` still needs to be able to return the
-- new row (Postgrest/Supabase requires the returned row to pass a SELECT
-- policy, otherwise the whole insert fails with a generic "violates
-- row-level security policy" error even though the INSERT itself was
-- allowed).
drop policy if exists "creator can view own household" on public.households;
create policy "creator can view own household"
  on public.households for select
  using (created_by = auth.uid());

drop policy if exists "authenticated users can create a household" on public.households;
create policy "authenticated users can create a household"
  on public.households for insert
  with check (auth.uid() = created_by);

-- ── household_members ───────────────────────────────────────────────────
drop policy if exists "members can view fellow members" on public.household_members;
create policy "members can view fellow members"
  on public.household_members for select
  using (public.is_household_member(household_id));

-- A user may only ever insert a row for themselves, and only as:
--   - 'owner' of a household they just created, or
--   - 'member' joining via a pending invite addressed to their own
--     (verified, OTP-confirmed) email.
drop policy if exists "user can create or join via invite" on public.household_members;
create policy "user can create or join via invite"
  on public.household_members for insert
  with check (
    user_id = auth.uid()
    and (
      (
        role = 'owner'
        and exists (
          select 1 from public.households h
          where h.id = household_members.household_id
            and h.created_by = auth.uid()
        )
      )
      or (
        role = 'member'
        and exists (
          select 1 from public.household_invites i
          where i.household_id = household_members.household_id
            and i.status = 'pending'
            and lower(i.email) = lower(auth.jwt() ->> 'email')
        )
      )
    )
  );

drop policy if exists "member can leave" on public.household_members;
create policy "member can leave"
  on public.household_members for delete
  using (user_id = auth.uid());

-- ── household_invites ───────────────────────────────────────────────────
drop policy if exists "members or invitee can view invite" on public.household_invites;
create policy "members or invitee can view invite"
  on public.household_invites for select
  using (
    public.is_household_member(household_id)
    or lower(email) = lower(auth.jwt() ->> 'email')
  );

drop policy if exists "members can create invites" on public.household_invites;
create policy "members can create invites"
  on public.household_invites for insert
  with check (
    public.is_household_member(household_id)
    and invited_by = auth.uid()
  );

-- Members can revoke; the invitee can accept (flip status) — the app is
-- responsible for only ever writing 'accepted' as the invitee and
-- 'revoked' as a member.
drop policy if exists "members revoke, invitee accepts" on public.household_invites;
create policy "members revoke, invitee accepts"
  on public.household_invites for update
  using (
    public.is_household_member(household_id)
    or lower(email) = lower(auth.jwt() ->> 'email')
  )
  with check (
    public.is_household_member(household_id)
    or lower(email) = lower(auth.jwt() ->> 'email')
  );
