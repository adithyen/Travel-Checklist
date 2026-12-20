# Database Schema & Inventory Math

Both Phase 1 (SQLite via Drift) and Phase 2 (Neon PostgreSQL via Drizzle ORM) share a mirror relational schema with UUIDv4 primary keys, optimistic `version` integers, `created_at`, `updated_at`, and `deleted_at` soft-delete timestamps.

## Core Tables

| Table | Purpose |
| --- | --- |
| `journeys` | Trip metadata, type, custom type, start/return timestamps, status, budget, currency, share flags |
| `journey_destinations` | Ordered destinations, accommodations, and stopover dates |
| `travel_companions` | Companions linked to a journey (for ownership/sharing/assignments) |
| `categories` | Default + custom item categories with icon key, color hex, sort order |
| `bags` | Luggage containers with empty/max weights, type, status, ownership, QR token |
| `compartments` | Nested compartments inside bags |
| `journey_items` | Unified item record holding planned, outbound packed, acquired, consumed, discarded, gifted, left-behind, returned-to-owner, lost, damaged, lent, return-packed, and home-verified quantities |
| `item_allocations` | Splits an item's quantity across multiple bags and compartments |
| `inventory_events` | Immutable audit log for undo, history, and idempotent sync |
| `checkpoints` | Multi-destination verification stops |
| `checkpoint_verifications` | Independent per-checkpoint verified/missing/unverified snapshots |
| `shopping_items` | Pre-travel shopping list with move-to-packing & expense linking |
| `journey_tasks` | Pre-departure and post-travel tasks separate from inventory quantities |
| `expenses` | Optional multi-currency expenses linked optionally to items without double-counting |
| `borrow_records` | Detailed borrowed/lent/shared ownership obligations |
| `documents` | Offline document & receipt metadata + local/cloud attachment refs |
| `reminders` | Scheduled notifications for trips, last-minute items, checkouts, and returns |
| `library_items` | Personal reusable master item library independent of trips |
| `templates` & `template_items` | Built-in and custom reusable packing templates |
| `sync_outbox` / `sync_cursors` | Persistent offline mutation queue and cloud sync watermarks |

## Inventory Formulas (Enforced in Domain & DB Guards)

Let:
- `outbound = packed_outbound_qty`
- `total_acquired = outbound + acquired_qty`
- `gone = consumed_qty + discarded_qty + gifted_qty + left_behind_qty + returned_to_owner_qty`

Then:
- `available_active = max(0, total_acquired - gone - lost_qty)`
- `return_eligible = max(0, total_acquired - gone)` *(includes `lost_qty` so missing items stay visible as unresolved)*
- `return_needed = (return_requirement == 'not_required') ? 0 : max(0, available_active)`
- `remaining_to_pack_return = max(0, return_needed - packed_return_qty)`
- `remaining_to_verify_home = max(0, return_needed - verified_home_qty)`
- `is_fully_consumed_or_disposed = (total_acquired > 0 && available_active == 0 && lost_qty == 0 && lent_qty == 0)`
