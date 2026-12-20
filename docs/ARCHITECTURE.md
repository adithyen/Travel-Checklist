# Architecture — Travel Checklist

## Monorepo Structure

```
Travel-Checklist/
├── mobile/                  # Phase 1: Flutter + Dart offline-first mobile app
│   ├── lib/
│   │   ├── app/             # Theme, router/navigation, root shell
│   │   ├── core/            # Domain math, parsers, constants, smart rules
│   │   ├── data/
│   │   │   ├── local/       # Drift SQLite tables, DAOs, migrations
│   │   │   ├── repositories/# Offline-first repositories & outbox queue
│   │   │   ├── backup/      # JSON archive, CSV, PDF, plain-text export/import
│   │   │   └── sync/        # Phase 2 bidirectional sync client
│   │   ├── features/
│   │   │   ├── journeys/    # Journey list, creation, duplication, dashboard, reports
│   │   │   ├── checklists/  # Packing, On-the-Go, Return, Quick-Add, Bulk Paste
│   │   │   ├── luggage/     # Bags, compartments, multi-bag splitting, weights, QR
│   │   │   ├── checkpoints/ # Multi-destination verification checkpoints
│   │   │   ├── library/     # Master item library & reusable checklist templates
│   │   │   ├── modules/     # Pre-travel shopping, tasks, expenses, documents, borrow/lent
│   │   │   ├── reminders/   # Local notifications & alert center
│   │   │   └── settings/    # Theme, units, security lock, backup, Phase 2 account/sync
│   └── test/                # Comprehensive unit & widget tests
├── web/                     # Phase 2: Next.js (App Router, TypeScript) on Vercel
│   ├── src/
│   │   ├── db/              # Drizzle ORM schema & Neon PostgreSQL connection
│   │   ├── lib/             # Shared inventory calculation, auth, sync engine
│   │   ├── app/api/         # Auth, Sync, Trips, Collaboration, Cloud Backup REST APIs
│   │   └── app/             # Responsive web UI with feature parity
└── docs/                    # Setup, architecture, database, testing, deployment docs
```

## Core Architectural Principles

1. **Offline-First Single Source of Truth**:
   - All Phase 1 features run completely offline against local SQLite (`drift`).
   - All primary keys are client-generated UUIDv4 strings so records created offline synchronize cleanly in Phase 2 without ID collisions.
2. **Unified Inventory Ledger**:
   - The 3 core checklists (**Packing**, **On-the-Go**, **Return**) are live computed views over `journey_items`, `item_allocations`, and `inventory_events`—never 3 independent tables that drift apart.
   - Four independent verification dimensions are preserved separately: `packed_outbound_qty`, active travel presence, `packed_return_qty`, and `verified_home_qty`.
3. **Append-Only Inventory Event Log**:
   - Every quantity mutation appends an immutable `inventory_events` row containing `event_type`, `quantity_delta`, `before_snapshot_json`, `after_snapshot_json`, `idempotency_key`, and `occurred_at`.
   - Enables instant Undo, full item lifecycle history, historical checkpoint integrity, and conflict-safe synchronization.
4. **Phase 2 Sync & Conflict Resolution**:
   - Local mutations enqueue into `sync_outbox`.
   - When signed in, the sync client pushes idempotent events/records to `/api/sync/push` and pulls deltas via `/api/sync/pull?cursor=...`.
   - Compatible additive inventory events (e.g., consuming 1 bottle on phone while consuming 1 on web) merge cleanly; incompatible edits (concurrent deletion vs edit, or over-consumption) surface an explicit conflict record for user resolution.
