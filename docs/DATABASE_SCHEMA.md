# Database Schema & Inventory Math (v1.0.5)

Repack persists data across two storage engines:
1. **Local Mobile SQLite (`mobile/lib/data/local/database.dart`)**: `AppDatabase` (`schemaVersion = 1`) managed by Drift in `travel_checklist_v1.sqlite` with `PRAGMA foreign_keys = ON` and **22 tables**.
2. **Cloud Web & Sync PostgreSQL (`web/src/db/schema.ts`)**: Neon PostgreSQL managed by Drizzle ORM (`drizzle-orm ^0.41.0`) with **23 tables**, supporting both Zero-Knowledge E2EE vault storage (`users`, `encrypted_vaults`) and normalized multi-user sync (`journeys` through `sync_outbox_records`).

All primary keys are client-generated UUIDv4 strings (`text`), timestamps are UTC, and domain tables implement soft deletes (`deleted_at`) plus optimistic locking (`version`).

---

## 1. Mobile Drift SQLite Schema (`mobile/lib/data/local/database.dart`)

> **Note on class vs. SQLite table names**: Drift converts CamelCase table classes to `snake_case` SQLite tables (verified in `mobile/lib/data/local/database.g.dart`). Notably, `TravelCompanions` maps to `travel_companions`, `Documents` maps to `documents`, and `Reminders` maps to `reminders`.

### 1.1 `journeys` (`Journeys`)
Core trip metadata and budgeting settings.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `name` | `TEXT` | NOT NULL | Trip title |
| `trip_type` | `TEXT` | `'vacation'`, NOT NULL | e.g., `iv_tour`, `vacation`, `custom` |
| `custom_trip_type` | `TEXT` | NULL | Custom label when `trip_type = 'custom'` |
| `description` | `TEXT` | NULL | Optional summary |
| `start_at` | `DATETIME` | NOT NULL | Departure timestamp (UTC) |
| `expected_return_at` | `DATETIME` | NULL | Return timestamp (UTC) |
| `status` | `TEXT` | `'planning'`, NOT NULL | `planning`, `upcoming`, `ongoing`, `completed`, `cancelled`, `archived` |
| `cover_image_path` | `TEXT` | NULL | Local image path |
| `notes` | `TEXT` | NULL | Trip notes |
| `expense_tracking_enabled` | `BOOL` | `true`, NOT NULL | Enables expense tracking UI |
| `budget_amount` | `REAL` | NULL | Optional budget |
| `currency` | `TEXT` | `'INR'`, NOT NULL | ISO currency code |
| `is_shared` | `BOOL` | `false`, NOT NULL | Collaboration flag |
| `owner_user_id` | `TEXT` | NULL | Cloud owner user ID |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic concurrency version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC last update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.2 `journey_destinations` (`JourneyDestinations`)
Ordered destinations, accommodation details, and stopover windows for a journey.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `name` | `TEXT` | NOT NULL | Destination name |
| `accommodation` | `TEXT` | NULL | Hotel / stay name |
| `arrival_at` | `DATETIME` | NULL | Arrival UTC timestamp |
| `departure_at` | `DATETIME` | NULL | Departure UTC timestamp |
| `notes` | `TEXT` | NULL | Stopover notes |
| `sort_order` | `INTEGER` | `0`, NOT NULL | Display order |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.3 `travel_companions` (`TravelCompanions`)
People traveling on the journey (used for assignments, sharing, and borrow tracking).

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `name` | `TEXT` | NOT NULL | Companion name |
| `email` | `TEXT` | NULL | Optional email |
| `role` | `TEXT` | `'companion'`, NOT NULL | Companion role label |
| `phone` | `TEXT` | NULL | Optional phone |
| `notes` | `TEXT` | NULL | Notes |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.4 `categories` (`Categories`)
18 seeded default categories (`AppConstants.defaultCategories`) plus user-defined categories.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | e.g., `cat_clothing`, `cat_misc`, or `cat_<8-char>` |
| `name` | `TEXT` | NOT NULL | Category name |
| `icon_key` | `TEXT` | `'category'`, NOT NULL | Maps to Material icon via `AppConstants.iconFromKey` |
| `color_hex` | `TEXT` | `'#94A3B8'`, NOT NULL | Accent hex color |
| `sort_order` | `INTEGER` | `100`, NOT NULL | Sort order |
| `is_default` | `BOOL` | `false`, NOT NULL | `true` for seeded categories |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.5 `bags` (`Bags`)
Physical luggage containers with weight limits, status, and QR luggage tag token.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `name` | `TEXT` | NOT NULL | Bag name |
| `bag_type` | `TEXT` | `'Backpack'`, NOT NULL | Bag type label |
| `empty_weight_grams` | `REAL` | NULL | Tare weight in grams |
| `max_weight_grams` | `REAL` | NULL | Weight cap in grams |
| `is_cabin` | `BOOL` | `true`, NOT NULL | Cabin vs checked baggage |
| `ownership` | `TEXT` | `'owned'`, NOT NULL | `owned`, etc. |
| `owner_name` | `TEXT` | NULL | Owner if borrowed/shared |
| `status` | `TEXT` | `'ok'`, NOT NULL | Operational status |
| `photo_path` | `TEXT` | NULL | Local bag photo |
| `qr_token` | `TEXT` | NOT NULL | Format: `TC-BAG-<bagId>` |
| `notes` | `TEXT` | NULL | Bag notes |
| `sort_order` | `INTEGER` | `0`, NOT NULL | Display order |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.6 `compartments` (`Compartments`)
Sub-pockets or compartments inside a bag.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `bag_id` | `TEXT` | FK -> `bags.id` (`ON DELETE CASCADE`), NOT NULL | Parent bag |
| `name` | `TEXT` | NOT NULL | Compartment name |
| `sort_order` | `INTEGER` | `0`, NOT NULL | Display order |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.7 `journey_items` (`JourneyItems`)
Single Unified Inventory Source of Truth backing the **Packing**, **On-the-Go**, and **Return** checklists.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `name` | `TEXT` | NOT NULL | Item name |
| `category_id` | `TEXT` | NULL | Category reference (e.g., `cat_misc`) |
| `unit` | `TEXT` | `'pieces'`, NOT NULL | `pieces`, `pairs`, `packets`, `bottles`, `g`, `kg`, `ml`, `L`, `sets`, `boxes`, `rolls` |
| `item_type` | `TEXT` | `'reusable'`, NOT NULL | `reusable`, `consumable`, `disposable`, `custom` |
| `priority` | `TEXT` | `'normal'`, NOT NULL | `essential`, `normal`, `optional` |
| `source` | `TEXT` | `'home'`, NOT NULL | `home`, `purchased`, `gift`, `borrowed`, `complimentary`, `souvenir`, `food_drink`, `replacement`, `custom` |
| `return_requirement` | `TEXT` | `'must_return'`, NOT NULL | `must_return`, `optional`, `not_required` |
| `owner_type` | `TEXT` | `'self'`, NOT NULL | `self` or `other` |
| `owner_name` | `TEXT` | NULL | Lender / owner name |
| `is_last_minute` | `BOOL` | `false`, NOT NULL | Last-minute packing flag |
| `is_shared_group_item` | `BOOL` | `false`, NOT NULL | Shared group item flag |
| `planned_qty` | `REAL` | `1.0`, NOT NULL | Planned outbound qty (`0.0` for pure on-the-go acquisitions) |
| `packed_outbound_qty` | `REAL` | `0.0`, NOT NULL | Confirmed packed from home |
| `acquired_qty` | `REAL` | `0.0`, NOT NULL | Acquired during trip |
| `consumed_qty` | `REAL` | `0.0`, NOT NULL | Consumed / eaten / used up |
| `discarded_qty` | `REAL` | `0.0`, NOT NULL | Discarded / thrown away |
| `gifted_qty` | `REAL` | `0.0`, NOT NULL | Gifted away |
| `left_behind_qty` | `REAL` | `0.0`, NOT NULL | Intentionally left behind |
| `returned_to_owner_qty` | `REAL` | `0.0`, NOT NULL | Returned to original owner |
| `lost_qty` | `REAL` | `0.0`, NOT NULL | Currently missing/lost |
| `damaged_qty` | `REAL` | `0.0`, NOT NULL | Recorded damaged units |
| `lent_qty` | `REAL` | `0.0`, NOT NULL | Temporarily lent out |
| `packed_return_qty` | `REAL` | `0.0`, NOT NULL | Packed for return journey |
| `verified_home_qty` | `REAL` | `0.0`, NOT NULL | Verified safely back home |
| `unit_weight_grams` | `REAL` | NULL | Weight per unit in grams |
| `purchase_price` | `REAL` | NULL | Purchase price |
| `currency` | `TEXT` | NULL | Price currency |
| `acquired_at` | `DATETIME` | NULL | Acquisition timestamp |
| `purchase_location` | `TEXT` | NULL | Place acquired |
| `merchant` | `TEXT` | NULL | Store / vendor |
| `description` | `TEXT` | NULL | Description |
| `notes` | `TEXT` | NULL | Notes |
| `tags_json` | `TEXT` | `'[]'`, NOT NULL | JSON array of tags |
| `photo_path` | `TEXT` | NULL | Local item photo path |
| `receipt_path` | `TEXT` | NULL | Local receipt path |
| `library_item_id` | `TEXT` | NULL | Source `library_items.id` |
| `sort_order` | `INTEGER` | `0`, NOT NULL | Display order |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.8 `item_allocations` (`ItemAllocations`)
Splits an item's quantity across one or more bags and optional compartments.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_item_id` | `TEXT` | FK -> `journey_items.id` (`ON DELETE CASCADE`), NOT NULL | Item being allocated |
| `bag_id` | `TEXT` | FK -> `bags.id` (`ON DELETE CASCADE`), NOT NULL | Target bag |
| `compartment_id` | `TEXT` | NULL | Optional `compartments.id` (cleared to `NULL` on compartment delete) |
| `quantity` | `REAL` | `1.0`, NOT NULL | Quantity inside this container |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.9 `inventory_events` (`InventoryEvents`)
Immutable append-only ledger powering Undo, item lifecycle audit logs, and sync idempotency.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `journey_item_id` | `TEXT` | FK -> `journey_items.id` (`ON DELETE CASCADE`), NOT NULL | Target item |
| `event_type` | `TEXT` | NOT NULL | e.g., `created`, `packed_outbound`, `unpacked_outbound`, `acquired`, `consumed`, `discarded`, `gifted`, `left_behind`, `returned_to_owner`, `lost`, `recovered`, `lent`, `recovered_from_borrower`, `damaged`, `packed_return`, `verified_home`, `bag_transfer`, `checkpoint_verification`, `undo` |
| `quantity_delta` | `REAL` | `0.0`, NOT NULL | Signed delta |
| `before_snapshot_json` | `TEXT` | NULL | JSON snapshot of 13 quantity fields before mutation |
| `after_snapshot_json` | `TEXT` | NULL | JSON snapshot of 13 quantity fields after mutation |
| `note` | `TEXT` | NULL | Human-readable event note |
| `actor_name` | `TEXT` | NULL | Actor display name |
| `idempotency_key` | `TEXT` | NOT NULL | UUIDv4 deduplication key |
| `is_reversed` | `BOOL` | `false`, NOT NULL | `true` once undone via `undoEvent` |
| `occurred_at` | `DATETIME` | NOT NULL | UTC timestamp |

### 1.10 `checkpoints` (`Checkpoints`)
Ordered multi-destination repack/verification stops.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `name` | `TEXT` | NOT NULL | Stop label |
| `location` | `TEXT` | NULL | Stop location |
| `notes` | `TEXT` | NULL | Optional display notes + encoded `__SELECTIVE_SCOPE__:` JSON (see Section 4) |
| `scheduled_at` | `DATETIME` | NULL | Scheduled time |
| `completed_at` | `DATETIME` | NULL | Completion timestamp; freezes checkpoint snapshot when non-null |
| `total_expected_items_snapshot` | `INTEGER` | NULL | Cached total items |
| `verified_items_snapshot` | `INTEGER` | NULL | Cached verified count |
| `missing_items_snapshot` | `INTEGER` | NULL | Cached missing count |
| `sort_order` | `INTEGER` | `0`, NOT NULL | Stop ordering |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.11 `checkpoint_verifications` (`CheckpointVerifications`)
Per-item verification rows inside a checkpoint.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `checkpoint_id` | `TEXT` | FK -> `checkpoints.id` (`ON DELETE CASCADE`), NOT NULL | Parent checkpoint |
| `journey_item_id` | `TEXT` | FK -> `journey_items.id` (`ON DELETE CASCADE`), NOT NULL | Target item |
| `item_name_snapshot` | `TEXT` | NOT NULL | Item name snapshot |
| `expected_qty_snapshot` | `REAL` | NOT NULL | Expected quantity (full active or bag-split capped qty) |
| `verified_qty` | `REAL` | `0.0`, NOT NULL | Verified quantity |
| `status` | `TEXT` | `'pending'`, NOT NULL | `pending`, `verified`, `missing`, `skipped` |
| `note` | `TEXT` | NULL | Verification note |
| `verified_at` | `DATETIME` | NULL | Verification UTC timestamp |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.12 `shopping_items` (`ShoppingItems`)
Pre-travel shopping items with optional move-to-packing and expense creation.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `name` | `TEXT` | NOT NULL | Item to buy |
| `category_id` | `TEXT` | NULL | Category ID |
| `quantity` | `REAL` | `1.0`, NOT NULL | Quantity |
| `unit` | `TEXT` | `'pieces'`, NOT NULL | Unit |
| `estimated_price` | `REAL` | NULL | Estimated price |
| `currency` | `TEXT` | `'INR'`, NOT NULL | Currency |
| `deadline_at` | `DATETIME` | NULL | Purchase deadline |
| `assigned_to` | `TEXT` | NULL | Assignee name |
| `is_purchased` | `BOOL` | `false`, NOT NULL | Purchased state |
| `moved_to_packing` | `BOOL` | `false`, NOT NULL | True once converted to packing item |
| `linked_journey_item_id` | `TEXT` | NULL | Created `journey_items.id` |
| `notes` | `TEXT` | NULL | Notes |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.13 `journey_tasks` (`JourneyTasks`)
Pre-departure, during-trip, and post-travel tasks separate from item counts.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `title` | `TEXT` | NOT NULL | Task title |
| `phase` | `TEXT` | `'pre_departure'`, NOT NULL | `pre_departure`, `during_trip`, `post_travel` |
| `due_at` | `DATETIME` | NULL | Due timestamp |
| `is_completed` | `BOOL` | `false`, NOT NULL | Completion flag |
| `completed_at` | `DATETIME` | NULL | Completion timestamp |
| `assigned_to` | `TEXT` | NULL | Assignee |
| `notes` | `TEXT` | NULL | Notes |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.14 `expenses` (`Expenses`)
Pre-travel and during-travel expenses with de-duplicated links to items or shopping entries.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `title` | `TEXT` | NOT NULL | Expense title |
| `category` | `TEXT` | `'Shopping'`, NOT NULL | Expense category |
| `phase` | `TEXT` | `'during_travel'`, NOT NULL | `pre_travel` or `during_travel` |
| `amount` | `REAL` | NOT NULL | Total amount |
| `quantity` | `REAL` | `1.0`, NOT NULL | Quantity |
| `unit_price` | `REAL` | NULL | Derived or explicit unit price |
| `discount` | `REAL` | `0.0`, NOT NULL | Discount amount |
| `tax` | `REAL` | `0.0`, NOT NULL | Tax amount |
| `currency` | `TEXT` | `'INR'`, NOT NULL | Currency code |
| `payment_method` | `TEXT` | NULL | Payment method |
| `merchant` | `TEXT` | NULL | Store / vendor |
| `receipt_path` | `TEXT` | NULL | Local receipt image/file path |
| `linked_journey_item_id` | `TEXT` | NULL | Optional `journey_items.id` |
| `linked_shopping_item_id` | `TEXT` | NULL | Optional `shopping_items.id` |
| `notes` | `TEXT` | NULL | Notes |
| `spent_at` | `DATETIME` | NOT NULL | Expense timestamp |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.15 `borrow_records` (`BorrowRecords`)
Tracks obligations for items borrowed from others or lent to companions.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `journey_item_id` | `TEXT` | FK -> `journey_items.id` (`ON DELETE CASCADE`), NOT NULL | Related item |
| `direction` | `TEXT` | NOT NULL | `borrowed_from_other`, `lent_to_other`, `shared` |
| `person_name` | `TEXT` | NOT NULL | Counterparty name |
| `quantity` | `REAL` | `1.0`, NOT NULL | Quantity |
| `expected_return_at` | `DATETIME` | NULL | Expected return date |
| `current_holder` | `TEXT` | NULL | Current holder |
| `last_location` | `TEXT` | NULL | Last known location |
| `is_settled` | `BOOL` | `false`, NOT NULL | Settled upon `returned_to_owner` / `recovered_from_borrower` |
| `settled_at` | `DATETIME` | NULL | Settlement timestamp |
| `notes` | `TEXT` | NULL | Notes |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.16 `documents` (`Documents`)
Offline travel documents, tickets, IDs, and receipt metadata.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `title` | `TEXT` | NOT NULL | Document title |
| `doc_category` | `TEXT` | `'Ticket'`, NOT NULL | e.g., `Ticket` |
| `file_path` | `TEXT` | NULL | Local attachment path |
| `mime_type` | `TEXT` | NULL | Attachment MIME type |
| `reference_code` | `TEXT` | NULL | PNR / booking reference |
| `notes` | `TEXT` | NULL | Notes |
| `is_sensitive` | `BOOL` | `false`, NOT NULL | Sensitive document marker |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.17 `reminders` (`Reminders`)
Scheduled local notification rules linked to journeys, items, or checkpoints.

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `journey_id` | `TEXT` | FK -> `journeys.id` (`ON DELETE CASCADE`), NOT NULL | Parent journey |
| `journey_item_id` | `TEXT` | NULL | Optional item reference |
| `checkpoint_id` | `TEXT` | NULL | Optional checkpoint reference |
| `title` | `TEXT` | NOT NULL | Notification title |
| `body` | `TEXT` | NULL | Notification body |
| `reminder_type` | `TEXT` | `'custom'`, NOT NULL | `pre_departure`, `last_minute`, `checkout`, `return_packing`, `post_travel`, `borrowed_return`, `custom` |
| `remind_at` | `DATETIME` | NOT NULL | Trigger timestamp (UTC) |
| `is_enabled` | `BOOL` | `true`, NOT NULL | Enabled flag |
| `is_dismissed` | `BOOL` | `false`, NOT NULL | Dismissed flag |
| `notification_id` | `INTEGER` | NOT NULL | Platform notification integer ID |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.18 `library_items` (`LibraryItems`)
Personal reusable master item catalog independent of individual trips (seeded from `TemplateSeeds.starterLibraryItems`).

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | `lib_<slug>` or UUIDv4 |
| `name` | `TEXT` | NOT NULL | Item name |
| `category_id` | `TEXT` | NULL | Category ID |
| `default_quantity` | `REAL` | `1.0`, NOT NULL | Default quantity |
| `unit` | `TEXT` | `'pieces'`, NOT NULL | Default unit |
| `item_type` | `TEXT` | `'reusable'`, NOT NULL | Item type |
| `priority` | `TEXT` | `'normal'`, NOT NULL | Priority |
| `return_requirement` | `TEXT` | `'must_return'`, NOT NULL | Return requirement |
| `is_favorite` | `BOOL` | `false`, NOT NULL | Favorite flag |
| `default_last_minute` | `BOOL` | `false`, NOT NULL | Default last-minute flag |
| `unit_weight_grams` | `REAL` | NULL | Weight per unit |
| `associated_trip_types_json` | `TEXT` | `'[]'`, NOT NULL | JSON array of trip types |
| `notes` | `TEXT` | NULL | Notes |
| `last_used_at` | `DATETIME` | NULL | Last added to a journey |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

### 1.19 `templates` (`Templates`) & `template_items` (`TemplateItems`)
Built-in (`TemplateSeeds.builtInTemplates`) and custom reusable packing templates.

**`templates`**:

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | Built-in slug or UUIDv4 |
| `name` | `TEXT` | NOT NULL | Template name |
| `trip_type` | `TEXT` | `'custom'`, NOT NULL | Associated trip type |
| `description` | `TEXT` | NULL | Description |
| `is_built_in` | `BOOL` | `false`, NOT NULL | `true` for seeded templates |
| `version` | `INTEGER` | `1`, NOT NULL | Optimistic version |
| `created_at` | `DATETIME` | NOT NULL | UTC creation time |
| `updated_at` | `DATETIME` | NOT NULL | UTC update time |
| `deleted_at` | `DATETIME` | NULL | Soft-delete timestamp |

**`template_items`**:

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `template_id` | `TEXT` | FK -> `templates.id` (`ON DELETE CASCADE`), NOT NULL | Parent template |
| `name` | `TEXT` | NOT NULL | Item name |
| `category_id` | `TEXT` | NULL | Category ID |
| `quantity` | `REAL` | `1.0`, NOT NULL | Default quantity |
| `unit` | `TEXT` | `'pieces'`, NOT NULL | Unit |
| `item_type` | `TEXT` | `'reusable'`, NOT NULL | Item type |
| `priority` | `TEXT` | `'normal'`, NOT NULL | Priority |
| `return_requirement` | `TEXT` | `'must_return'`, NOT NULL | Return requirement |
| `is_last_minute` | `BOOL` | `false`, NOT NULL | Last-minute flag |
| `sort_order` | `INTEGER` | `0`, NOT NULL | Item ordering |

### 1.20 `sync_outbox` (`SyncOutbox`) & `sync_conflicts` (`SyncConflicts`)
Offline mutation queue and local conflict store.

**`sync_outbox`**:

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `entity_type` | `TEXT` | NOT NULL | e.g., `journey` |
| `entity_id` | `TEXT` | NOT NULL | Target record ID |
| `operation` | `TEXT` | NOT NULL | `upsert`, `delete`, `event` |
| `payload_json` | `TEXT` | NOT NULL | JSON change summary |
| `idempotency_key` | `TEXT` | NOT NULL | UUIDv4 |
| `retry_count` | `INTEGER` | `0`, NOT NULL | Retry counter |
| `last_error` | `TEXT` | NULL | Last sync failure |
| `created_at` | `DATETIME` | NOT NULL | Queue insertion timestamp |
| `synced_at` | `DATETIME` | NULL | Set when vault/sync succeeds |

**`sync_conflicts`**:

| Column | Type | Default / Nullability | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | PK, NOT NULL | UUIDv4 |
| `entity_type` | `TEXT` | NOT NULL | Conflicting entity type |
| `entity_id` | `TEXT` | NOT NULL | Conflicting entity ID |
| `title` | `TEXT` | NOT NULL | Display title |
| `local_json` | `TEXT` | NOT NULL | Local payload |
| `remote_json` | `TEXT` | NOT NULL | Remote payload |
| `reason` | `TEXT` | NOT NULL | Conflict reason |
| `is_resolved` | `BOOL` | `false`, NOT NULL | Resolution state |
| `created_at` | `DATETIME` | NOT NULL | Conflict detection time |

---

## 2. Web Neon PostgreSQL Schema (`web/src/db/schema.ts`)

### 2.1 Zero-Knowledge E2EE & Auth Tables

#### `users`
| Column | Type | Constraints / Defaults | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `text` | PK | UUIDv4 |
| `email` | `text` | `NOT NULL`, `UNIQUE` | Normalized lowercase email |
| `name` | `text` | `NOT NULL` | Display name |
| `password_hash` | `text` | NULL | `bcryptjs` hash (`NULL` for Google-only users) |
| `google_sub` | `text` | `UNIQUE` | Google OIDC subject ID |
| `avatar_url` | `text` | NULL | Google profile picture URL |
| `e2ee_salt` | `text` | NULL | 16-byte random salt (Base64) for `PBKDF2-SHA256` |
| `e2ee_verifier` | `text` | NULL | Client-encrypted JSON `{"iv":"...","ciphertext":"..."}` of `'REPACK_KEY_OK'` |
| `created_at` | `timestamptz` | `defaultNow()`, `NOT NULL` | Account creation |
| `updated_at` | `timestamptz` | `defaultNow()`, `NOT NULL` | Last update |

#### `encrypted_vaults`
Stores the user's entire encrypted snapshot (`EncryptedVaultSnapshot` / `BackupService` JSON) as opaque ciphertext.

| Column | Type | Constraints / Defaults | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `text` | PK | UUIDv4 |
| `user_id` | `text` | `NOT NULL`, `UNIQUE`, FK -> `users.id` (`ON DELETE CASCADE`) | One vault per user |
| `iv` | `text` | `NOT NULL` | 12-byte AES-GCM IV (Base64) |
| `ciphertext` | `text` | `NOT NULL` | AES-256-GCM ciphertext + 16-byte GCM tag (Base64) |
| `alg` | `text` | `'AES-256-GCM'`, `NOT NULL` | Cipher identifier |
| `kdf` | `text` | `'PBKDF2-SHA256-100000'`, `NOT NULL` | KDF identifier |
| `version` | `integer` | `1`, `NOT NULL` | Monotonic optimistic version (`409` on stale `expectedVersion`) |
| `updated_at` | `timestamptz` | `defaultNow()`, `NOT NULL` | Last vault update |

### 2.2 Normalized Sync & Collaboration Tables

The remaining 21 tables in `web/src/db/schema.ts` power `/api/sync`, `/api/journeys/*`, and `/api/invitations/accept`. Note that `documents`, `reminders`, and `sync_conflicts` live in Drift SQLite (and inside the E2EE encrypted vault snapshot), whereas `trip_memberships`, `trip_invitations`, and `sync_outbox_records` are Neon PostgreSQL-only tables.

| PostgreSQL Table | Mirrors Drift Table? | PostgreSQL-Specific Columns / Indexes / Constraints |
| :--- | :--- | :--- |
| `journeys` | `journeys` | `owner_user_id` FK -> `users.id` (`NOT NULL`, `CASCADE`); index `journeys_owner_idx(owner_user_id, updated_at)`. |
| `journey_destinations` | `journey_destinations` | Same columns (`double precision` / `timestamptz`); FK -> `journeys.id` (`CASCADE`). |
| `travel_companions` | `travel_companions` | Same columns; FK -> `journeys.id` (`CASCADE`). |
| `categories` | `categories` | Adds `user_id` FK -> `users.id` (`CASCADE`). |
| `bags` | `bags` | Same columns; FK -> `journeys.id` (`CASCADE`). |
| `compartments` | `compartments` | Same columns; FK -> `bags.id` (`CASCADE`). |
| `journey_items` | `journey_items` | Omits local `photo_path` / `receipt_path`; adds index `journey_items_journey_idx(journey_id, updated_at)`. |
| `item_allocations` | `item_allocations` | Same columns; FKs -> `journey_items.id` & `bags.id` (`CASCADE`). |
| `inventory_events` | `inventory_events` | Adds unique index `inventory_events_idempotency_idx(idempotency_key)` for retry deduplication. |
| `checkpoints` | `checkpoints` | Same columns; FK -> `journeys.id` (`CASCADE`). |
| `checkpoint_verifications` | `checkpoint_verifications` | Same columns; FKs -> `checkpoints.id` & `journey_items.id` (`CASCADE`). |
| `shopping_items` | `shopping_items` | Same columns; FK -> `journeys.id` (`CASCADE`). |
| `journey_tasks` | `journey_tasks` | Same columns; FK -> `journeys.id` (`CASCADE`). |
| `expenses` | `expenses` | Omits local `receipt_path`; FK -> `journeys.id` (`CASCADE`). |
| `borrow_records` | `borrow_records` | Same columns; FKs -> `journeys.id` & `journey_items.id` (`CASCADE`). |
| `library_items` | `library_items` | Adds `user_id` FK -> `users.id` (`NOT NULL`, `CASCADE`). |
| `templates` | `templates` | Adds `user_id` FK -> `users.id` (`CASCADE`) and `is_shared` (`boolean`, default `false`). |
| `template_items` | `template_items` | Same columns; FK -> `templates.id` (`CASCADE`). |
| `trip_memberships` | *Cloud-only* | `id` (PK), `journey_id` (FK -> `journeys.id`, `CASCADE`), `user_id` (FK -> `users.id`, `CASCADE`), `role` (`'contributor'`), `created_at`. Unique index `trip_memberships_unique_idx(journey_id, user_id)`. |
| `trip_invitations` | *Cloud-only* | `id` (PK), `journey_id` (FK -> `journeys.id`, `CASCADE`), `token` (`UNIQUE`), `role` (`'contributor'`), `email`, `invited_by_user_id` (FK -> `users.id`, `CASCADE`), `expires_at`, `accepted_by_user_id` (FK -> `users.id`), `accepted_at`, `created_at`. |
| `sync_outbox_records` | Mirrors `sync_outbox` | `id` (PK), `user_id` (FK -> `users.id`, `CASCADE`), `device_id`, `idempotency_key`, `entity_type`, `entity_id`, `operation`, `processed_at`. Unique index `sync_outbox_user_idem_idx(user_id, idempotency_key)`. |

---

## 3. Inventory Equations & Validation Rules

Implemented identically in `InventoryQuantities` (`mobile/lib/core/domain/inventory_math.dart`) and `computeInventory` (`web/src/lib/inventory.ts`), rounded to 3 decimal places (`round(x * 1000) / 1000`) with floating-point tolerance `1e-6`:

```text
totalAcquiredInventory = packedOutboundQty + acquiredQty

disposedOrGoneQty = consumedQty
                  + discardedQty
                  + giftedQty
                  + leftBehindQty
                  + returnedToOwnerQty

availableActiveQty = max(0, totalAcquiredInventory - disposedOrGoneQty - lostQty)

inHandQty          = max(0, availableActiveQty - lentQty)

returnEligiblePool = max(0, totalAcquiredInventory - disposedOrGoneQty)

shouldReturn       = (returnRequirement != 'not_required')

returnChecklistQty = shouldReturn ? availableActiveQty : 0

remainingToPackOutbound = (source == 'home') ? max(0, plannedQty - packedOutboundQty) : 0
remainingToPackReturn   = max(0, returnChecklistQty - packedReturnQty)
remainingToVerifyHome   = max(0, returnChecklistQty - verifiedHomeQty)
```

### Derived Status Flags & Validation Guards
- **Outbound flags**:
  - `isOutboundFullyPacked`: `source == 'home' && plannedQty > 0 && packedOutboundQty >= plannedQty - 1e-6`
  - `isOutboundPartiallyPacked`: `source == 'home' && packedOutboundQty > 1e-6 && packedOutboundQty < plannedQty - 1e-6`
- **Return flags**:
  - `isReturnFullyPacked`: `returnChecklistQty > 0 && packedReturnQty >= returnChecklistQty - 1e-6`
  - `isReturnPartiallyPacked` (Mobile): `returnChecklistQty > 0 && packedReturnQty > 1e-6 && packedReturnQty < returnChecklistQty - 1e-6`
  - `isVerifiedHomeComplete`: `returnChecklistQty > 0 && verifiedHomeQty >= returnChecklistQty - 1e-6`
- **Depletion & obligations**:
  - `isFullyDepletedInactive`: `totalAcquiredInventory > 1e-6 && availableActiveQty <= 1e-6 && lostQty <= 1e-6 && lentQty <= 1e-6`
  - `hasUnresolvedObligations`: `lostQty > 1e-6 || lentQty > 1e-6`
- **Disposition constraints** (`InventoryValidator.validateDisposition` / `validateDispositionAction`, `delta > 0`):
  - `consumed`, `discarded`, `gifted`, `left_behind`, `returned_to_owner`, `lost`, `lent`: `delta <= inHandQty + 1e-6`
  - `recovered`: `delta <= lostQty + 1e-6`
  - `recovered_from_borrower`: `delta <= lentQty + 1e-6`
  - `damaged` (Mobile): `delta <= availableActiveQty + 1e-6`

---

## 4. `checkpoints.notes` `__SELECTIVE_SCOPE__:` Schema

To support **Full Repack** vs. **Selective / Fresh-up Repack** checkpoints without altering the Drift SQLite schema (`schemaVersion = 1`) or breaking JSON backup compatibility, `SelectiveCheckpointScope` (`mobile/lib/data/repositories/travel_repository.dart`) embeds selective bag/item scope metadata inside `checkpoints.notes`.

### Serialization Format (`SelectiveCheckpointScope.serialize`)
- **Full Repack** (`bagIds.isEmpty && itemIds.isEmpty`):
  - Stores only `displayNotes.trim()`, or `NULL` if empty.
- **Selective / Fresh-up Repack** (`bagIds.isNotEmpty || itemIds.isNotEmpty`):
  - Appends the marker `__SELECTIVE_SCOPE__:` followed by compact JSON:
    ```text
    __SELECTIVE_SCOPE__:{"bags":["<bagUuid1>","<bagUuid2>"],"items":["<itemUuid1>"]}
    ```
  - If `displayNotes` is non-empty, it precedes the marker separated by a newline:
    ```text
    Quick hotel overnight stop
    __SELECTIVE_SCOPE__:{"bags":["<bagUuid1>"],"items":[]}
    ```

### Parsing & Resolution Rules (`SelectiveCheckpointScope.parse`)
1. Searches `rawNotes` for the literal marker `__SELECTIVE_SCOPE__:`.
2. Everything before the marker is trimmed into `displayNotes` (null if empty).
3. Everything after the marker is decoded via `jsonDecode` into `bagIds` (`map['bags']`) and `itemIds` (`map['items']`). Malformed JSON falls back safely to a non-selective scope with `displayNotes = rawNotes.trim()`.
4. `isSelective` evaluates to `bagIds.isNotEmpty || itemIds.isNotEmpty`.
5. When `TravelRepository._resolveCheckpointTargets` evaluates a selective checkpoint, items explicitly in `itemIds` expect `availableActiveQty`, while items allocated to opened `bagIds` expect `min(availableActiveQty, sum(item_allocations.quantity where bagId IN bagIds))`.
