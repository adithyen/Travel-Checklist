# Changelog

All notable changes to **Repack** (formerly *Travel Checklist*) are documented in this file.
Releases are tracked via annotated Git tags (`v1.0.0`–`v1.0.5`) across the `/mobile` Flutter app and `/web` Next.js + Neon PostgreSQL platform.

---

## [v1.0.5] — 2026-12-21

**Mobile:** `1.0.5+6` | **Web:** `1.0.5` | **Tag:** `v1.0.5`

### Fixed
- **Accurate Split-Bag Counts in Selective Checkpoints:** Updated selective (`Fresh-up`) checkpoint item resolution in `mobile/lib/data/repositories/travel_repository.dart` and `web/src/components/TravelWebApp.tsx` so opening a subset of bags displays and tracks only the allocated split quantity inside those selected bags rather than the item's total journey quantity.
- **Bag & Compartment Split Breakdown UI:** Displayed clear per-bag and per-compartment split breakdowns across checkpoint verifications and luggage views in `mobile/lib/features/checkpoints/checkpoints_sheet.dart` and `web/src/components/TravelWebApp.tsx`.

### Changed
- **Android Native Debug Symbol Stripping:** Added `ndk { debugSymbolLevel = "NONE" }` to the `release` build type in `mobile/android/app/build.gradle.kts`, keeping split release APKs lean at **22.3 MB** (`arm64-v8a`) and **19.9 MB** (`armeabi-v7a`).

### Tests
- Added selective checkpoint split-allocation regression assertions in `mobile/test/widget_test.dart` (10 mobile tests + 3 web tests passing).

---

## [v1.0.4] — 2026-12-21

**Mobile:** `1.0.4+5` | **Web:** `1.0.4` | **Tag:** `v1.0.4`

### Added
- **Edit Trip Dates & Details (Mobile & Web):** Added full post-creation editing for journey name, trip type, start date, expected return date, notes, and lifecycle status on both platforms:
  - **Mobile:** Added `Edit Trip Dates & Details` action in `mobile/lib/features/checklists/journey_detail_screen.dart` and edit modal support in `mobile/lib/features/journeys/journeys_screen.dart`.
  - **Web:** Added trip details & date editing form in `web/src/components/TravelWebApp.tsx`.

---

## [v1.0.3] — 2026-12-21

**Mobile:** `1.0.3+4` | **Web:** `1.0.3` | **Tag:** `v1.0.3`

### Added
- **Editable Checkpoints & Reordering:** Added `updateCheckpoint` and `reorderCheckpoints` in `mobile/lib/data/repositories/travel_repository.dart` and corresponding UI in `mobile/lib/features/checkpoints/checkpoints_sheet.dart` and `web/src/components/TravelWebApp.tsx`, enabling renaming stops, switching between **Full** and **Selective** bag scopes after creation, and drag/hold-tap reordering.
- **Transparent Adaptive Logo:** Updated `mobile/assets/repack_logo.png` and `web/public/repack-logo.png` with transparent backgrounds for crisp in-app rendering.

### Changed
- **67% Smaller Split Android APKs:** Configured R8 code shrinking (`isMinifyEnabled = true`), resource shrinking (`isShrinkResources = true`), and custom ProGuard keep rules (`mobile/android/app/proguard-rules.pro`) in `mobile/android/app/build.gradle.kts`, paired with `--split-per-abi` and `--obfuscate --split-debug-info`.

---

## [v1.0.2] — 2026-12-21

**Mobile:** `1.0.2+3` | **Web:** `1.0.2` | **Tag:** `v1.0.2`

### Added
- **Full Bag & Compartment CRUD + Inline Splits:** Expanded `mobile/lib/features/luggage/luggage_sheet.dart`, `journey_detail_screen.dart`, `travel_repository.dart`, and `web/src/components/TravelWebApp.tsx` with full create/rename/delete workflows for bags and compartments, itemized bag contents inspection, and inline Bag / Compartment / Split-Across-Bags assignment directly inside `+ Add Item` and `+ Acquired`.
- **Flexible Multi-Checkpoint Repack:** Introduced **Full** vs **Selective / Fresh-up** checkpoints (filtering only items in opened bags), insert-between stops (`insertAtIndex`), automatic pending verification syncing (`syncPendingCheckpointItems`), and one-tap **Verify All** support.
- **Adaptive Launcher Icon:** Added borderless Gradient 2 white Repack launcher foreground drawables (`ic_launcher_foreground.png`), `ic_launcher_background.xml`, and `mipmap-anydpi-v26` adaptive icon definitions (`ic_launcher.xml`, `ic_launcher_round.xml`), plus updated Web PWA icons (`icon-192.png`, `icon-512.png`, `icon.png`).

---

## [v1.0.1] — 2026-12-20

**Mobile:** `1.0.1+2` | **Web:** `1.0.1` | **Tag:** `v1.0.1`

### Added
- **Repack Rebranding & Custom Identity:** Renamed the Android application label to **Repack**, added custom launcher icons and in-app brand assets (`repack_logo.png`), and updated PWA manifest metadata (`web/public/manifest.json`).
- **Google OAuth 2.0 Sign-In:** Added `/api/auth/google` and `/api/auth/google/callback` routes on Next.js (`openid email profile` scopes) and `SyncService.signInWithGoogle` using `flutter_web_auth_2` with the `repack://` Android deep-link callback (`AndroidManifest.xml`).
- **Zero-Knowledge End-to-End Encrypted Vault:** Implemented client-side `PBKDF2-SHA256` + `AES-256-GCM` encryption (`mobile/lib/core/security/e2ee_service.dart` and `web/src/lib/e2ee.ts`), encrypted key verifier validation, and the `/api/vault` Neon PostgreSQL endpoint (`encrypted_vaults` table) with optimistic version conflict checks (`HTTP 409`) and plaintext payload rejection (`HTTP 400`).
- **E2EE Automated Tests:** Added `web/src/lib/__tests__/e2ee.test.ts` and E2EE unit tests in `mobile/test/widget_test.dart`.

---

## [v1.0.0] — 2026-12-20

**Mobile:** `1.0.0+1` | **Web:** `1.0.0` | **Tag:** `v1.0.0`

### Added
- **Phase 1 — Offline-First Flutter Android App (`/mobile`):**
  - Drift SQLite schema (`22` tables) and Riverpod reactive state management working 100% offline with zero account required.
  - **Core 3-List Inventory Engine:** *Packing From Home*, *Acquired On-the-Go*, and *Auto-Generated Return Checklist* (`Return Qty = Packed Outbound + Acquired - Consumed - Discarded - Gifted - Left Behind - Returned to Owner - Lost` when returnable, while keeping lost items flagged as unresolved obligations).
  - **Belongings Lifecycle & Audit Log:** Consumed, Discarded, Gifted, Left Behind, Lent, Lost, Damaged, Recovered, and Returned-to-Owner dispositions with full `inventory_events` history and one-tap Undo.
  - **Luggage & QR Tags:** Multi-bag and compartment allocations, weight calculation summaries, and opaque `TC-BAG-<id>` QR luggage tags (`qr_flutter`).
  - **Multi-Checkpoint Repack & Trip Modules:** Stop-by-stop verification snapshots, Pre-Trip Shopping, Tasks, Expenses, Borrow Records, Documents, Local Reminders, Reusable Templates, Rule-Based Smart Packing Suggestions, and Multi-Line Bulk Paste Parser.
  - **Local Backup & Exports:** Full/single-journey JSON backup & validated restore (`BackupService`), CSV spreadsheet, A4 PDF checklist (`pdf`), and Plain Text sharing.
- **Phase 2 — Synchronized Next.js + Neon PostgreSQL Platform (`/web`):**
  - Next.js 15 App Router web application deployed at `https://travel-checklist-livid.vercel.app` with Drizzle ORM PostgreSQL schema (`web/src/db/schema.ts`), JWT session auth (`/api/auth/register`, `/api/auth/login`, `/api/auth/me`), bidirectional sync (`/api/sync`), and unit-tested inventory math (`web/src/lib/__tests__/inventory.test.ts`).
  - Mobile `SyncService` configured to target the live Vercel production deployment by default (`defaultServerUrl`).
