# Family Sync / Household Sharing — Implementation Plan

Status: **planned, not started** (as of 2026-11-29).

## Goal & confirmed constraints

The user wants **full family data sync** (not just shopping lists — recipes,
pantry, shopping lists, and meal plans should all be shared across a
household), with these constraints:

- Willing to use an **online hosting server**, as long as it's **self-hosted**
  rather than a third-party SaaS platform (no Firebase, Supabase, AWS
  Amplify, etc.).
- Sync latency of **"within a minute or next app open" is acceptable** — no
  need for instant push notifications, which avoids requiring Firebase Cloud
  Messaging / APNs (both third-party push services).
- Household size: **5+ people/devices**.

## Current state of the codebase (as of this plan)

- [lib/core/database/tables/sync_queue_table.dart](lib/core/database/tables/sync_queue_table.dart)
  — schema-only stub table (`entityType`, `entityId`, `operation`, `data`
  JSON, `createdAt`, `retryCount`, `error`). Nothing reads/writes it yet.
- [lib/core/network/api_client.dart](lib/core/network/api_client.dart) —
  empty placeholder class, no HTTP implementation.
- No auth, no household/device concept, no server, no sync engine exist yet.
- `shopping_lists` table already has `isSynced`/`isDeleted`/`updatedAt` —
  ahead of the curve. Other tables (e.g. `shopping_items`) are missing
  `updatedAt`/soft-delete and need a migration before sync can do
  last-write-wins conflict resolution on them.

## Agreed architecture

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

## Phased implementation plan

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

Ask the user which phase to start with — recommended starting point is
**Phase 1 (schema migration)** since it's required regardless of later
server/transport choices.
