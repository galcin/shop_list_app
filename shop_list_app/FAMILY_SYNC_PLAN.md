# Family Sync / Household Sharing — Implementation Plan

Status: **in progress** — auth foundation landed 2026-12-02 (see below). Household/invite/data-sync still not started.

## Goal & constraints (updated 2026-12-02 — supersedes the self-hosted decision below)

The user wants **full family data sync** (not just shopping lists — recipes,
pantry, shopping lists, and meal plans should all be shared across a
household).

- **Decision reversed 2026-12-02: the backend will be Supabase** (hosted
  Postgres + Auth), not a self-hosted relay server. The "no third-party SaaS"
  constraint below is no longer in effect.
- Auth: **email OTP (one-time 6-digit code)**, no passwords, no magic-link
  (avoids deep-link/universal-link setup). Chosen partly for security —
  guarantees the stored email is real/verified, not arbitrary.
- Household size: **5+ people/devices**.
- Invite-by-email design (not yet implemented): a `household_invites` table
  in Supabase (email, household_id, invited_by, status) guarded by Row Level
  Security. The owner inserts an invite row for an email; no transactional
  "you've been invited" email is sent automatically (would need custom SMTP
  config in Supabase) — the invitee must be told out-of-band to install the
  app and sign in with that email, at which point the app finds the pending
  invite row and offers to join.

## What's implemented so far (2026-12-02)

- Supabase project created; URL + anon/publishable key stored in
  [lib/core/config/supabase_config.dart](lib/core/config/supabase_config.dart)
  (safe to commit — it's the public anon key, protected by RLS; never add the
  `service_role` key here).
- `supabase_flutter` dependency added; `Supabase.initialize(...)` called in
  [lib/main.dart](lib/main.dart) before `runApp`.
- New `lib/features/auth/` slice (domain/data/presentation), following the
  project's usual Clean Architecture conventions:
  - Domain entity `AppAuthUser` (named to avoid colliding with Supabase's own
    `AuthUser` class), `IAuthRepository`, use cases `SendOtpUseCase` /
    `VerifyOtpUseCase` / `SignOutUseCase` (all `Either<Failure, T>`).
  - Data: `SupabaseAuthRepository` wraps `Supabase.instance.client.auth`
    (`signInWithOtp`, `verifyOTP(type: OtpType.email)`, `signOut`,
    `onAuthStateChange`).
  - Presentation: `authProviders` (Riverpod), `AccountPage` — email entry →
    6-digit code entry → signed in/out, reachable from Settings → "Account"
    → route `/settings/account`.
- **This is additive only** — signing in does not gate app usage or sync any
  data yet; it just establishes "who you are" ahead of the household/invite
  work. Verified `flutter analyze` clean and full `flutter test` suite
  (270/270) still passes.

## What's implemented so far (2026-12-02, part 2 — household/invites)

- SQL schema + RLS at
  [supabase/migrations/0001_household_invites.sql](supabase/migrations/0001_household_invites.sql)
  — run once in the Supabase SQL Editor. Tables: `households`,
  `household_members` (one row per user per household; `role` is
  `'owner'`/`'member'`; denormalized `email` column for display without
  needing admin access to `auth.users`), `household_invites` (`status`
  `'pending'`/`'accepted'`/`'revoked'`, unique partial index so only one
  pending invite per household+email). A `SECURITY DEFINER` helper function
  `is_household_member()` avoids RLS self-recursion on `household_members`.
  First-cut model: **a user belongs to at most one household**.
- New `lib/features/family/` slice (domain/data/presentation), same
  Clean Architecture shape as `auth`: entities `Household` /
  `HouseholdMember` / `HouseholdInvite`; `IHouseholdRepository` +
  `SupabaseHouseholdRepository`; use cases for create/get-mine/get-members/
  invite/get-my-pending-invites/get-household-invites/accept/revoke/leave.
  `FamilyPage` (Settings → Family → `/settings/family`) handles all three
  states: signed-out prompt, signed-in-no-household (pending invites to
  accept + create-household form), and in-a-household (member list,
  invite-by-email form, leave button).
- Still **no data sync** — this only manages household membership/invites,
  not shopping lists/recipes/pantry/meal-plan content. Verified
  `flutter analyze` clean and full `flutter test` suite (270/270) passes.

## Still to design/build

- Data sync for recipes/pantry/meal plans (shopping lists are now done —
  see below). Same approach can likely be reused: per-entity remoteId +
  mirror Supabase table + push/pull in a sync service, registered with the
  same scheduler.
- No automatic "you've been invited" email is sent yet (would need custom
  SMTP configured in the Supabase dashboard) — invitees must be told
  out-of-band to sign in with the invited email.

## Shopping list sync — IMPLEMENTED (2026-12-02, part 3)

- Local schema (Drift v14, migration in
  [app_database.dart](lib/core/database/app_database.dart)): `shopping_lists`
  gained `remoteId`; `shopping_items` gained `remoteId`/`updatedAt`/
  `isSynced`/`isDeleted`. Items are now soft-deleted (tombstoned) instead of
  hard-deleted, and every mutation in
  [shopping_list_data_source.dart](lib/features/shopping_lists/data/datasources/shopping_list_data_source.dart)
  resets `isSynced` to false and bumps `updatedAt`; `remoteId` (a UUID) is
  generated at creation time for both lists and items.
- Supabase mirror schema at
  [supabase/migrations/0002_shopping_sync.sql](supabase/migrations/0002_shopping_sync.sql)
  (run after 0001) — `shopping_lists`/`shopping_items` tables keyed by
  `remote_id`, scoped by `household_id` (lists) / joined through the parent
  list (items), RLS via the `is_household_member()` helper, plus the same
  `grant ... to authenticated` statements the first migration needed.
  **Known limitation**: `productId`/`categoryId` on items are per-device
  integer FKs into the local product catalogue and are deliberately **not**
  synced in this first pass — only name/quantity/unit/checked/sort order
  travel across devices.
- [ShoppingListSyncService](lib/core/sync/shopping_list_sync_service.dart):
  push (upload local rows where `isSynced=false`, generating/saving a
  `remoteId` first if missing, via Supabase `upsert`) then pull (fetch all
  remote rows for the household, apply any whose `updatedAt` is newer than
  the local copy — last-write-wins; insert new local rows for remote rows
  not seen locally yet). Records the sync time in `app_meta` under
  `AppMetaKeys.lastShoppingSyncAt`.
- Scheduling: [app.dart](lib/app.dart)'s `_AppState` runs one sync shortly
  after launch, on every app resume (`AppLifecycleState.resumed`), and on a
  `Timer.periodic` every **3 hours** while the app is in the foreground —
  per the user's "check once every 2-3 hours" requirement. True background
  sync while the app is fully closed is NOT implemented (would need
  WorkManager/BGTaskScheduler — a later phase if ever needed). The sync
  runner ([sync_providers.dart](lib/core/sync/sync_providers.dart)) is a
  no-op if the user isn't signed in or isn't in a household yet.
- Manual testing aid: Settings → Family → household view has a "Sync now"
  button plus a "Last synced: ..." indicator, so sync can be tested
  immediately instead of waiting for the 3-hour timer.
- Verified: `flutter analyze` clean, full `flutter test` suite (270/270)
  passes (including the pre-existing migration test, after fixing a bug
  this change surfaced — see note below).

### Gotcha fixed along the way

SQLite rejects `ALTER TABLE ... ADD COLUMN` for a `NOT NULL` column with a
**non-constant** default (e.g. `CURRENT_TIMESTAMP`) — only `CREATE TABLE`
allows that. The `shopping_items.updatedAt` migration step
(`dateTime().withDefault(currentDateAndTime)`) hit exactly this and failed
silently (caught by the migration's generic "already exists" try/catch,
which masked the real error), leaving the column missing and crashing row
mapping. Fixed by raw-adding the column as plain nullable `INTEGER` and
backfilling from `createdAt`, same pattern already used elsewhere in this
file for `product_categories.createdAt`/`updatedAt`.

## (Superseded) original self-hosted plan — kept for reference

Previously the constraint was: willing to use an online hosting server, but
**only if self-hosted** (no Firebase/Supabase/Amplify), with a device-token
based invite-code join flow and no email/password auth at all, plus a custom
Dart `shelf`/SQLite relay server. That direction is no longer being pursued
(see "Goal & constraints" above) — details below are historical context
only.

## Current state of the codebase (as of this plan)

- [lib/core/database/tables/sync_queue_table.dart](lib/core/database/tables/sync_queue_table.dart)
  — schema-only stub table (`entityType`, `entityId`, `operation`, `data`
  JSON, `createdAt`, `retryCount`, `error`). Nothing reads/writes it yet.
- [lib/core/network/api_client.dart](lib/core/network/api_client.dart) —
  empty placeholder class, no HTTP implementation.
- No household/device concept, no server, no sync engine exist yet (auth
  now exists — see above).
- `shopping_lists` table already has `isSynced`/`isDeleted`/`updatedAt` —
  ahead of the curve. Other tables (e.g. `shopping_items`) are missing
  `updatedAt`/soft-delete and need a migration before sync can do
  last-write-wins conflict resolution on them.

## (Historical) agreed architecture — self-hosted relay, superseded

Self-hosted, schema-agnostic relay server + client-side merge logic (fits
the existing offline-first/Drift design):

1. **Household & auth** — no email/password system. One member creates a
   "Household", shares an invite code/QR; other members redeem it once. Each
   device gets a long-lived API token tied to `(householdId, deviceId)`.
2. **Server** — a small Dart `shelf` (or `dart_frog`) service + SQLite,
   deployable as a single Docker container to a cheap VPS (Hetzner/DO
   ~$5/mo) or a home server/Raspberry Pi. It's a **dumb relay** only —
   stores opaque JSON blobs (same shape as `SyncQueue`:
   entityType/entityId/operation/data/updatedAt) tagged with a
   household-wide monotonic sequence number. Two endpoints:
   - `POST /sync/push` — batch-append this device's outbox entries.
   - `GET /sync/pull?since=<seq>` — return entries after `seq` from *other*
     devices in the household.
3. **Client sync engine** — reuses `SyncQueue` as the outbox:
   - Every repository write (recipe/product/pantry/shopping list/meal plan
     save & delete) gets an enqueue call capturing entity type/id/operation/
     JSON snapshot.
   - `SyncEngine` runs on: app resume, a foreground periodic timer, and a
     background task (WorkManager/BGTaskScheduler, ~15 min minimum interval
     — the realistic floor without FCM/APNs).
   - Push unsent outbox rows → server; pull new rows since last cursor
     (stored in `app_meta`) → apply locally via existing repositories, using
     **last-write-wins** on `updatedAt`; deletes are tombstones.
4. **Transport security** — put the server behind Caddy or a Cloudflare
   Tunnel for free automatic HTTPS. Data only ever touches the self-hosted
   server, never a third party's database.

## (Historical) phased implementation plan — self-hosted, superseded

1. **Schema prep** — migration (next version, v13) adding missing
   `updatedAt`/`isDeleted` columns app-wide so every synced table supports
   last-write-wins + soft-delete tombstones consistently.
2. **Outbox wiring** — enqueue `SyncQueueEntry` rows from every repository's
   write/delete methods (recipes, products, product_categories, pantry
   items, shopping lists/items, meal plans/slots).
3. **Household/device identity** — local `Household`/`Device` domain
   entities + repository, invite-code create/join flow, real `ApiClient`
   HTTP implementation (replace the placeholder).
4. **Server** — the shelf relay + SQLite + Docker deploy instructions
   (separate small Dart project, not part of the Flutter app itself).
5. **Sync engine + UI** — push/pull loop, cursor tracking in `app_meta`,
   Settings → "Family" screen (create/join household, member list, manual
   "Sync now" button, last-synced indicator).

## Next action when resuming this work

Extend the same remoteId + mirror-table + push/pull pattern to recipes,
pantry, and meal plans (each needs its own Drift migration for
remoteId/updatedAt/isDeleted/isSynced where missing, its own Supabase mirror
table + RLS, and its own sync-service push/pull logic registered with the
same `_AppState` scheduler in [app.dart](lib/app.dart)).

