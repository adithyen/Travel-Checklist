# Travel Checklist — Complete Belongings & Journey Lifecycle Manager

A two-phase, offline-first travel checklist and belongings lifecycle management system designed for College IV tours, vacations, holidays, family trips, trekking, business travel, and custom journeys.

## Phases & Architecture

- **Phase 1 — Mobile Application (`/mobile`)**: Built with **Flutter & Dart**, **Riverpod**, and **SQLite (Drift)**. Operates 100% offline-first without requiring an account or internet connection.
- **Phase 2 — Synchronized Web Application & Cloud Backend (`/web`)**: Built with **Next.js (App Router, TypeScript)**, hosted on **Vercel**, and backed by **Neon PostgreSQL (Lakebase Postgres)** via **Drizzle ORM** with bidirectional mobile-web synchronization and collaborative trip management.

## Core Three-List Lifecycle Model

Every journey maintains three interconnected views over a single unified inventory ledger (`journey_items` + `inventory_events`):

1. **Packing List (Items Taken from Home)**: Add planned items, pack partially or fully with visual confirmation & haptic feedback, assign to bags/compartments, and flag last-minute items. Only confirmed packed quantities enter active travel inventory.
2. **On-the-Go List (Items Acquired During Travel)**: Record purchases, gifts, borrowed items, souvenirs, and food/drinks during the trip with optional receipt, merchant, price, currency, and ownership tracking.
3. **Auto-Generated Return Checklist**: Dynamically aggregates confirmed packed items + on-the-go acquisitions, minus consumed, discarded, gifted, intentionally left behind, or returned-to-owner quantities—while tracking **Return Packing** and **Home Verification** independently, and keeping **Lost** or **Lent** items clearly visible until resolved.

## Key Features

- Full item lifecycle tracking (packed, acquired, in use, partially/fully consumed, discarded, gifted, lent, borrowed, lost, recovered, damaged, intentionally left behind, returned to owner, packed for return, verified home) with complete audit trail and Undo support.
- Quantity-based inventory math (integers & decimals, custom units, negative-quantity guards, multi-bag quantity splitting).
- Multi-destination checkpoints with independent historical verification states.
- Luggage & compartment management with estimated weight tracking and QR codes.
- Pre-travel shopping list, pre-departure & post-travel tasks, optional multi-currency expense tracker, local travel documents, and local notifications.
- Reusable master item library, built-in & custom travel checklist templates (with duplicate merge detection), and rule-based offline packing suggestions.
- Local backup & restore (JSON archive), plus CSV, PDF, and plain-text exports.
- Phase 2: Optional user accounts, bidirectional conflict-aware offline-to-cloud sync with Neon PostgreSQL, collaborative shared trips (Owner / Admin / Contributor / Viewer), and synchronized Next.js web app.
