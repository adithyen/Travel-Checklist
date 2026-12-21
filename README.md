# Repack — Offline-First & Zero-Knowledge Travel Checklist

**Repack** is a two-phase, offline-first travel checklist and belongings lifecycle manager built for College IV tours, vacations, holidays, family trips, trekking, business travel, and multi-stop journeys.

It pairs a **100% offline-first Flutter Android app** (`mobile/`) with a **synchronized Next.js 15 web app** (`web/`) backed by **Zero-Knowledge End-to-End Encrypted (E2EE) cloud vaults** on Neon PostgreSQL.

[![Release](https://img.shields.io/github/v/release/adithyen/Travel-Checklist?label=Android%20APK&color=00A8E8)](https://github.com/adithyen/Travel-Checklist/releases/tag/v1.0.5)
[![Web App](https://img.shields.io/badge/Web%20App-Live%20on%20Vercel-10B981)](https://travel-checklist-livid.vercel.app)
[![Flutter](https://img.shields.io/badge/Mobile-Flutter%20%26%20Drift%20SQLite-02569B)](mobile/pubspec.yaml)
[![Next.js](https://img.shields.io/badge/Web-Next.js%2015%20%2B%20Neon%20Postgres-000000)](web/package.json)
[![Encryption](https://img.shields.io/badge/Privacy-AES--256--GCM%20%2B%20PBKDF2-14B8A6)](#zero-knowledge-e2ee--google-sign-in-privacy)

---

## Live App & Downloads

| Platform | Location | Details |
| :--- | :--- | :--- |
| **Web App (Live)** | [travel-checklist-livid.vercel.app](https://travel-checklist-livid.vercel.app) | Next.js 15 App Router, full 3-list & checkpoint parity, Google Sign-In, E2EE Vault unlock |
| **Android APK (`arm64-v8a`)** | [GitHub Release v1.0.5](https://github.com/adithyen/Travel-Checklist/releases/tag/v1.0.5) | **22.3 MB** — modern 64-bit Android phones (`1.0.5+6`, R8 minified & split per ABI) |
| **Android APK (`armeabi-v7a`)** | [GitHub Release v1.0.5](https://github.com/adithyen/Travel-Checklist/releases/tag/v1.0.5) | **19.9 MB** — older 32-bit ARM Android devices |

> **Offline-First Guarantee:** The Android app works with zero account, zero login, and zero internet access. Sign in with Google or Email only if you want optional Zero-Knowledge E2EE synchronization across mobile and web.

---

## Core 3-List Architecture

Every journey exposes three synchronized views over a single quantity-based inventory ledger (`journey_items` + `inventory_events`), ensuring outbound packing, mid-trip acquisitions, and return checks never drift out of sync.

1. **Packing List (From Home)**
   - Plan items to bring from home with integer/decimal quantities, units, priority (`essential`, `normal`, `optional`), item type (`reusable`, `consumable`, `disposable`, `custom`), return requirement (`must_return`, `optional`, `not_required`), and **Last-Minute** flags.
   - Only confirmed **Packed Outbound** quantities (`packedOutboundQty`) enter active travel inventory.
2. **Acquired On-the-Go**
   - Log items obtained during travel (`purchased`, `gift`, `borrowed`, `complimentary`, `souvenir`, `food_drink`, `replacement`, `custom`) with optional price, currency, merchant/shop, owner name (for borrowed items), and automatic expense recording.
3. **Auto-Generated Return Checklist**
   - Automatically aggregates what was actually taken from home plus what was acquired on the trip, subtracting consumed, discarded, gifted, intentionally left-behind, and returned-to-owner units.
   - Tracks **Return Packed** (`packedReturnQty`) and **Verified Home** (`verifiedHomeQty`) independently, while surfacing **Lost** (`lostQty`) and **Lent Out** (`lentQty`) obligations until resolved.

### Inventory Math Formulas

Implemented identically in [`mobile/lib/core/domain/inventory_math.dart`](mobile/lib/core/domain/inventory_math.dart) and [`web/src/lib/inventory.ts`](web/src/lib/inventory.ts):

```text
totalAcquiredInventory = packedOutboundQty + acquiredQty
disposedOrGoneQty      = consumedQty + discardedQty + giftedQty + leftBehindQty + returnedToOwnerQty
availableActiveQty     = max(0, totalAcquiredInventory - disposedOrGoneQty - lostQty)
inHandQty              = max(0, availableActiveQty - lentQty)

returnChecklistQty     = (returnRequirement != 'not_required') ? availableActiveQty : 0
remainingToPackReturn  = max(0, returnChecklistQty - packedReturnQty)
remainingToVerifyHome  = max(0, returnChecklistQty - verifiedHomeQty)
```

### Example: The "Noodles" Lifecycle

Suppose you plan **2 packets** of Noodles from home (`plannedQty = 2`, `returnRequirement = must_return` or `optional`):

1. **Departing Home:** You pack both packets (`packedOutboundQty = 2`) → `totalAcquiredInventory = 2`, `availableActiveQty = 2`.
2. **During the Trip:** You buy **2 more packets** on the go (`acquiredQty = 2`) → `totalAcquiredInventory = 4`, `availableActiveQty = 4`.
3. **Mid-Trip Consumption & Disposal:** You eat **3 packets** (`consumedQty = 3`) and throw away **1 damaged packet** (`discardedQty = 1`).
   - `disposedOrGoneQty = 3 + 1 = 4`
   - `availableActiveQty = max(0, 4 - 4 - 0) = 0`
   - `returnChecklistQty = 0` → Noodles automatically leave the active Return Checklist and appear under **Consumed, Discarded & Cleared History** with status `Cleared` (or `Consumed` if only consumed), complete with one-tap **Undo** if logged by mistake.
   - *(If you had eaten only 2 packets and lost 1, `availableActiveQty = 1` stays on the Return Checklist while the 1 lost packet stays flagged until recovered.)*

---

## System Architecture & 3-List Flow

```mermaid
flowchart LR
  subgraph Mobile["Flutter Android App (Offline-First)"]
    UI["Riverpod UI & 3-List Views"]
    Repo["TravelRepository & InventoryQuantities"]
    Drift["Drift SQLite (22 local tables)"]
    E2EEM["E2eeService (AES-256-GCM + PBKDF2)"]
    UI --> Repo --> Drift
    Drift --> E2EEM
  end

  subgraph Web["Next.js 15 Web App (Vercel)"]
    WebUI["TravelWebApp Client UI"]
    WebCrypto["Web Crypto API (e2ee.ts)"]
    API["Next.js Route Handlers (/api/vault, /api/auth/google)"]
    WebUI --> WebCrypto --> API
  end

  subgraph Cloud["Neon PostgreSQL Vault"]
    Users[("users (e2ee_salt, e2ee_verifier)")]
    Vaults[("encrypted_vaults (iv + ciphertext only)")]
    API --> Users
    API --> Vaults
  end

  E2EEM <-->|"Opaque Ciphertext JSON (PUT / GET /api/vault)"| API
```

```mermaid
flowchart TD
  Home["1. Packing List (From Home)"] -->|"packedOutboundQty"| Active["Active Travel Inventory Ledger"]
  OnTheGo["2. Acquired On-the-Go"] -->|"acquiredQty"| Active
  Active -->|"Consume / Discard / Gift / Leave Behind / Return to Owner"| Depleted["Cleared History (Audit Log + Undo)"]
  Active -->|"Mark Lost / Lend Out"| Unresolved["Flagged Unresolved Obligations"]
  Unresolved -->|"Recover Lost / Get Back Lent"| Active
  Active -->|"availableActiveQty (if return required/optional)"| Checkpoints["Multi-Checkpoint Repack (Full or Selective)"]
  Checkpoints -->|"All stops cleared"| ReturnList["3. Auto-Generated Return Checklist"]
  ReturnList -->|"packedReturnQty -> verifiedHomeQty"| HomeDone["Verified Safely Home"]
```

---

## Complete Feature Catalog

### 1. Multi-Journey Management & Readiness
- **13 Trip Types:** College IV Tour, Vacation, Holiday, Family Trip, Solo Trip, Business Trip, Trekking, Camping, Religious Trip, Educational Tour, Weekend Trip, International, and Custom.
- **Full Trip Editing (`Edit Trip & Dates`):** Edit trip name, type, custom type, start & expected return dates, status (`planning`, `upcoming`, `ongoing`, `completed`, `cancelled`, `archived`), destinations, companions, budget, and notes on both Android and Web.
- **Smart Status Prompt & Duplicate:** Suggests switching to `Ongoing` once departure passes; duplicate any past trip (`Duplicate Journey`) into a fresh journey.
- **Completion Readiness Check:** `checkCompletionReadiness` warns about unverified essential items, lost items, lent items, unreturned borrowed items, incomplete checkpoints, unverified return items, and pending tasks before marking a trip `completed`.

### 2. Item Lifecycle & Undo Audit Trail
- **Full Disposition Actions:** `Consume`, `Discard / Waste`, `Gift Away`, `Lend Out` (records companion), `Mark Lost`, `Leave Behind`, `Return to Owner` (borrowed items), `Recover Lost`, `Get Back Lent`, `Damaged`, and `Acquired More`.
- **Negative-Quantity Guards:** `InventoryValidator` prevents consuming, gifting, discarding, lending, or losing more than `inHandQty`.
- **Audit Log + One-Tap Undo:** Every disposition logs an `inventory_events` entry with `beforeSnapshotJson`, allowing instant reversal via **Undo** in the snackbar or **Activity Audit Trail**.
- **Borrow & Lent Tracking:** Dedicated `borrow_records` surface unsettled obligations in **Docs & Lent** (`Documents & Obligations`).

### 3. Bags, Compartments & Inline Split-Allocation
- **Full Bag & Compartment CRUD:** Create, edit, rename, and delete bags (`Main Suitcase`, `Cabin Trolley`, `Backpack`, `Laptop Bag`, `Handbag`, `Toiletry Pouch`, `Shopping Bag`, `Camera Bag`, `Custom`) and compartments (`Main`, `Front Pocket`, `Laptop Sleeve`, etc.).
- **Weight & Status Tracking:** Track empty weight, max weight limit (kg) with progress bars, unknown-weight item counts, and bag statuses (`OK`, `Checked In`, `Missing`, `Damaged`).
- **Itemized Contents Breakdown:** Each bag displays compartment-by-compartment and general contents with inline edit/move/remove controls.
- **Inline Bag / Compartment / Split Picker:** Inside both **`+ Add Item`** (Packing) and **`+ Acquired`** (On-the-Go), assign an item to a single bag/compartment or **split quantities across multiple bags and compartments** in one step.

### 4. Flexible Multi-Checkpoint Repack
- **Full vs. Selective / Fresh-up Mode:** Checkpoints support **Full Repack** (all active items across all bags) or **Selective Repack (Fresh-up Stop)** targeting only specific opened bags and/or extra chosen items.
- **Exact Split-Allocation Expected Counts:** In Selective mode, `_resolveCheckpointTargets` sums `item_allocations` inside the selected opened bags (capped by `availableActiveQty`), while explicitly chosen extra items expect their full active quantity—so if 2 shirts are in a Backpack and 3 in a Suitcase, opening only the Backpack expects **2**, not 5.
- **Insert-Between, Drag Reorder & Edit Anytime:** Insert stops at the start, between any two checkpoints (`Insert stop between #1 and #2`), or at the end; hold & drag to reorder stops (`ReorderableListView`); edit stop names, locations, or Selective scope anytime.
- **Auto-Sync & Verify All:** Opening an active checkpoint automatically syncs newly packed, acquired, or consumed items (`syncPendingCheckpointItems`) without mutating completed historical checkpoints, and **Verify All Remaining** marks all pending items verified in one tap.

### 5. Pre-Trip Shopping, Tasks & Expenses
- **Pre-Travel Shopping List:** Track items to buy before departure with estimated prices; marking an item purchased moves it straight into the Packing List without duplicates and optionally logs a trip expense.
- **Travel Tasks:** Separate checklist for non-inventory actions (`pre_departure`, `during_trip`, `post_travel`).
- **Optional Expense Tracker & Post-Trip Report:** Per-trip currency and budget remaining indicator, plus a comprehensive `Journey Report` summarizing packed, acquired, consumed, discarded, gifted, lost, recovered, damaged, returned, verified-home, checkpoint, and expense totals.

### 6. Templates, Master Library, Smart Rules & Bulk Paste
- **Templates & Duplicate Merge:** Apply built-in or user-saved templates (`Save Packing as Template`) with duplicate detection, or save items to the reusable **Master Item Library**.
- **Offline Smart Packing Rules:** `SmartPackingRules` recommends items and quantities based on trip type, trip duration, and destination keywords (e.g., hill stations/winter, trekking/camping, College IV tours, international).
- **Bulk Paste Parser:** Paste newline-, comma-, or semicolon-separated lists (`2 pairs of socks`, `3 pkts noodles`, `1.5 L water`) into `BulkItemParser` with automatic unit alias recognition and item-name unit inference.

### 7. Documents, QR Luggage Tags, Reminders & Exports
- **Local Travel Documents:** Store tickets, hotel bookings, permission letters, IDs/passports, insurance, and receipts with optional PNR/reference codes and a local-only sensitive flag.
- **QR Luggage Tags:** Generate scannable QR codes (`qr_flutter`) containing only an opaque `qrToken`—private item lists are never embedded in the QR code.
- **Offline Reminders:** Local scheduled notifications (`flutter_local_notifications` + `timezone`) for pre-departure, last-minute items, hotel checkouts, return packing, borrowed returns, and post-travel, with 1-hour snooze and dismiss.
- **Exports & Local Backup:** Export any journey to **PDF Checklist**, **CSV Spreadsheet**, **Plain Text**, or **JSON** (single journey or full backup), and restore from JSON with schema validation and duplicate-journey preview.

---

## Zero-Knowledge E2EE & Google Sign-In Privacy

Repack is engineered so **neither the server operator nor database administrators can read your travel data**:

1. **Authentication:** Sign in with **Google OAuth 2.0** (Web redirect or Android Chrome Custom Tabs via `flutter_web_auth_2` using the `repack://auth` callback scheme, requesting only `openid email profile`) or Email/Password.
2. **Client-Side Key Derivation:** Your encryption passphrase never leaves your device. Both Mobile (`E2eeService` in Dart `cryptography`) and Web (`e2ee.ts` in Web Crypto API) derive an identical 256-bit AES key using **PBKDF2-HMAC-SHA256** (`100,000` iterations, 16-byte random salt).
3. **Authenticated Encryption:** The full vault snapshot is encrypted locally with **AES-256-GCM** (random 12-byte IV + 16-byte authentication tag).
4. **Local Key Verification:** A verifier payload (`REPACK_KEY_OK` encrypted with your key) is stored on `users.e2ee_verifier` so wrong passphrases are rejected client-side before decryption.
5. **Opaque Cloud Storage:** `PUT /api/vault` accepts only `{ iv, ciphertext }` in `encrypted_vaults` (Neon PostgreSQL) and explicitly rejects plaintext JSON payloads (`400 Bad Request`).

---

## Monorepo Structure

```text
Travel Checklist/
├── mobile/                         # Offline-first Flutter Android app (v1.0.5+6)
│   ├── android/                    # Gradle config (R8/ProGuard, split APKs, repack:// scheme)
│   ├── assets/                     # Transparent Repack logo & adaptive icon assets
│   ├── lib/
│   │   ├── app/                    # Riverpod providers & Material 3 theme
│   │   ├── core/
│   │   │   ├── constants/          # Trip types, categories, units, checkpoint presets, templates
│   │   │   ├── domain/             # InventoryQuantities & InventoryValidator
│   │   │   ├── parsers/            # BulkItemParser
│   │   │   ├── security/           # E2eeService (AES-256-GCM + PBKDF2-SHA256)
│   │   │   └── smart/              # SmartPackingRules
│   │   ├── data/
│   │   │   ├── backup/             # JSON, CSV, PDF, Plain-Text export & restore
│   │   │   ├── local/              # Drift SQLite schema & migrations (22 tables)
│   │   │   ├── notifications/      # Local scheduled notification service
│   │   │   ├── repositories/       # TravelRepository (inventory, splits, selective checkpoints)
│   │   │   └── sync/               # Google OAuth + E2EE Vault sync client
│   │   └── features/               # Journeys, Checklists, Checkpoints, Luggage, Modules, Settings
│   └── test/                       # Flutter unit & widget tests
├── web/                            # Synchronized Next.js 15 App Router web app (v1.0.5)
│   └── src/
│       ├── app/api/                # Auth (Google/Email), /api/vault, /api/sync, /api/journeys
│       ├── components/             # TravelWebApp unified UI
│       ├── db/                     # Drizzle ORM schema & Neon PostgreSQL client
│       └── lib/                    # Web Crypto E2EE, inventory math, RBAC, tests
├── docs/                           # Technical documentation
│   ├── ARCHITECTURE.md
│   ├── DATABASE_SCHEMA.md
│   ├── DEPLOYMENT_AND_BACKUP.md
│   └── SETUP_AND_TESTING.md
├── CHANGELOG.md                    # Release history (v1.0.0 – v1.0.5)
└── README.md
```

---

## Documentation & Quick Start

- **Architecture & E2EE Spec:** [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- **Database Schema & Inventory Equations:** [docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md)
- **Deployment, APK Build Pipeline & Backups:** [docs/DEPLOYMENT_AND_BACKUP.md](docs/DEPLOYMENT_AND_BACKUP.md)
- **Local Setup & Testing Guide:** [docs/SETUP_AND_TESTING.md](docs/SETUP_AND_TESTING.md)
- **Release Notes:** [CHANGELOG.md](CHANGELOG.md)

### Quick Verification Commands

```bash
# Web unit tests & production build (from web/)
npm test
npm run build

# Flutter static analysis & unit/widget tests (from mobile/)
dart analyze
flutter test --no-pub
```
