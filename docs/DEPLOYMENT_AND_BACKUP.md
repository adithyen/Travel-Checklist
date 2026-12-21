# Deployment, Optimization, and Backup Guide

This document covers production hosting on Vercel, Neon PostgreSQL provisioning, Google OAuth redirect configuration, Android APK size optimization, release rollback policy, and all Repack backup/export formats.

---

## 1. Vercel Production Deployment

The synchronized Next.js 15 web app and API backend (`/web`) are deployed to Vercel under the **`travel-checklist`** project:

- **Production URL:** `https://travel-checklist-livid.vercel.app`
- **Mobile Default Target:** `SyncService.defaultServerUrl` in `mobile/lib/data/sync/sync_service.dart` defaults to `https://travel-checklist-livid.vercel.app`.
- **Health Endpoint:** `GET /api/health` executes `SELECT 1` against Neon PostgreSQL and returns `{"ok": true, "database": "neon-postgresql"}`.

### Deployment Steps

1. Authenticate Vercel CLI from `web/` (or link the existing `travel-checklist` project):

   ```powershell
   cd web
   npx vercel login
   npx vercel link
   ```

2. Configure required Environment Variables in Vercel Project Settings (Production & Preview):
   - `DATABASE_URL`
   - `DATABASE_URL_UNPOOLED`
   - `JWT_SECRET`
   - `GOOGLE_CLIENT_ID`
   - `GOOGLE_CLIENT_SECRET`

   > [!CAUTION]
   > Never store production secrets, database connection strings, or OAuth client secrets in documentation, client bundles, or committed `.env*` files.

3. Deploy to production:

   ```powershell
   cd web
   npx vercel --prod
   ```

---

## 2. Neon PostgreSQL Provisioning

- **Neon Project:** `travel-checklist` (serverless Postgres connected via `@neondatabase/serverless` and `drizzle-orm/pg-core`).
- **Schema Management:** Tables are defined in `web/src/db/schema.ts` and synchronized via `npm run db:push` (`web/drizzle.config.ts`).
- **Connection Strategy:**
  - `DATABASE_URL` (pooled endpoint) serves runtime Next.js API routes.
  - `DATABASE_URL_UNPOOLED` (direct endpoint) is used by `drizzle-kit push` for DDL changes.
- **Claimable Neon Workflow (if starting from a temporary instance):** If provisioned with `neon claim create`, accept ownership (`neon claim accept` from `web/`) within 72 hours so the database and branches remain permanent.
- **Zero-Knowledge Vault Guarantees (`/api/vault`):**
  - `GET /api/vault` returns the user's `e2eeSalt`, `e2eeVerifier`, and latest encrypted vault (`iv`, `ciphertext`, `alg`, `kdf`, `version`, `updatedAt`).
  - `PUT /api/vault` rejects unencrypted JSON payloads (HTTP `400`) and enforces optimistic concurrency control via `expectedVersion` (returning HTTP `409` on version mismatch so clients pull and merge before overwriting).
  - Plaintext travel data and user encryption passphrases are never transmitted to or stored in Neon PostgreSQL.

---

## 3. Google OAuth 2.0 Redirect URL Setup

Repack supports Google Sign-In on both Web and Android (`openid email profile` scopes, `prompt=select_account`, signed 10-minute HS256 `state` JWT).

### Authorized Redirect URIs (Google Cloud Console)

Register the following Authorized Redirect URIs on the Google OAuth 2.0 Web Client:

- **Production Web Callback:**
  `https://travel-checklist-livid.vercel.app/api/auth/google/callback`
- **Local Development Callback:**
  `http://localhost:3000/api/auth/google/callback`

### Mobile Deep-Link Callback (`repack://`)

- **Configured Deep-Link Target:** `repack://auth` (custom scheme `repack`, returning `repack://auth?token=<jwt>&email=<email>&name=<name>`)
- **How the Mobile Handoff Works:**
  1. `SyncService.signInWithGoogle()` in `mobile/lib/data/sync/sync_service.dart` opens `https://travel-checklist-livid.vercel.app/api/auth/google?platform=mobile` in Chrome Custom Tabs using `flutter_web_auth_2` with `callbackUrlScheme: 'repack'`.
  2. Google redirects back to `https://travel-checklist-livid.vercel.app/api/auth/google/callback`, which exchanges the authorization code server-side, creates/updates the user row, mints a 30-day session JWT, and redirects the mobile browser back into the app at `repack://auth?token=<jwt>&email=<email>&name=<name>`.
  3. `mobile/android/app/src/main/AndroidManifest.xml` registers `<data android:scheme="repack" />` on `com.linusu.flutter_web_auth_2.CallbackActivity`, allowing the `repack://auth` callback to return control seamlessly to Repack.

---

## 4. Android APK Optimization Pipeline

Starting in `v1.0.3` and refined in `v1.0.5`, the Android release pipeline reduces APK download size by ~67% compared to an unoptimized universal APK.

### Gradle & R8 Configuration (`mobile/android/app/build.gradle.kts`)

The `release` build type enables full shrinking and symbol stripping:

- `isMinifyEnabled = true` — activates R8 code shrinking, tree-shaking, and obfuscation.
- `isShrinkResources = true` — removes unused resources and assets.
- `ndk { debugSymbolLevel = "NONE" }` — strips native `.so` debug symbol tables from the packaged APK (added in `v1.0.5`).
- `proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")`

### ProGuard Keep Rules (`mobile/android/app/proguard-rules.pro`)

Preserves reflection-accessed Flutter engine, SQLite/Drift, local notification, lifecycle, and OAuth classes while suppressing non-Android desktop/Play Core warnings:

- Keeps `io.flutter.**`, `io.flutter.plugins.**`, `com.linusu.flutter_web_auth_2.**`, `com.dexterous.flutterlocalnotifications.**`, `eu.simonbinder.sqlite3_flutter_libs.**`, and `androidx.lifecycle.**`
- Suppresses warnings (`-dontwarn`) for `com.google.android.play.core.**`, `java.awt.**`, and `javax.swing.**`

### Release Build Command & Verified Outputs

```powershell
cd mobile
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/app/outputs/symbols --no-pub
```

- `--obfuscate --split-debug-info=...`: Obfuscates Dart symbol names and writes external debug symbol maps outside the APK.
- `--split-per-abi`: Generates separate ABI-specific APKs in `mobile/build/app/outputs/flutter-apk/`:

| Output File | ABI | Verified Size (`v1.0.5`) | Exact Bytes |
| :--- | :--- | :--- | :--- |
| `app-arm64-v8a-release.apk` | 64-bit ARM | **22.3 MB** | `23,385,845` |
| `app-armeabi-v7a-release.apk` | 32-bit ARM | **19.9 MB** | `20,827,707` |
| `app-x86_64-release.apk` | 64-bit x86 | **23.7 MB** | `24,886,726` |

> [!NOTE]
> `build.gradle.kts` currently configures `signingConfig = signingConfigs.getByName("debug")` for direct GitHub Release APK sideloading. Configure a dedicated release keystore (`key.properties`) before publishing to Google Play.

---

## 5. Rollback & Release Tag Policy (`v1.0.0`–`v1.0.5`)

Every production release is anchored to an immutable annotated Git tag (`v1.0.0` through `v1.0.5`), matching `mobile/pubspec.yaml` and `web/package.json` versions:

| Tag | Mobile Version | Web Version | Scope |
| :--- | :--- | :--- | :--- |
| `v1.0.0` | `1.0.0+1` | `1.0.0` | Phase 1 Flutter APK + Phase 2 Next.js & Neon PostgreSQL platform |
| `v1.0.1` | `1.0.1+2` | `1.0.1` | Repack branding, Google OAuth 2.0, Zero-Knowledge `AES-256-GCM` E2EE vault |
| `v1.0.2` | `1.0.2+3` | `1.0.2` | Adaptive launcher icon, full bag/compartment CRUD, inline splits, selective checkpoints |
| `v1.0.3` | `1.0.3+4` | `1.0.3` | Editable & drag-reorder checkpoints, transparent logo, R8 + split APK optimization |
| `v1.0.4` | `1.0.4+5` | `1.0.4` | Edit Trip Dates & Details across Mobile and Web |
| `v1.0.5` | `1.0.5+6` | `1.0.5` | Accurate selective checkpoint split-bag expected counts, split breakdown UI, stripped NDK symbols |

### Rollback Procedures

1. **Web / API Rollback (Vercel):**
   - Use the Vercel Dashboard (*Deployments -> Instant Rollback*) to promote the previous known-good deployment immediately, **or** check out the target tag and redeploy:

     ```powershell
     git checkout v1.0.4
     cd web
     npx vercel --prod
     ```

   - Schema changes in `web/src/db/schema.ts` are additive across `v1.0.0`–`v1.0.5`; older web builds remain compatible without destructive down-migrations.

2. **Mobile APK Rollback:**
   - Users can download any prior split APK from the corresponding GitHub Release tag (`https://github.com/adithyen/Travel-Checklist/releases/tag/v1.0.x`), or maintainers can rebuild from the tag:

     ```powershell
     git checkout v1.0.4
     cd mobile
     flutter pub get
     flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/app/outputs/symbols --no-pub
     ```

---

## 6. Backup & Export Formats

Repack provides offline-first local backups and journey exports in `mobile/lib/data/backup/backup_service.dart` (exposed in **Settings & Security** and the journey overflow menu in `journey_detail_screen.dart`), plus CSV export in `web/src/components/TravelWebApp.tsx`.

| Format | Scope | Generator | Contents & Guarantees |
| :--- | :--- | :--- | :--- |
| **JSON** | Full Workspace or Single Journey | `BackupService.buildJsonBackup` | Includes `app: "TravelChecklist"`, `schemaVersion: 1`, `scope` (`"full"` or `"single_journey"`), and all entity tables (`categories`, `libraryItems`, `templates`, `templateItems`, `journeys`, `destinations`, `companions`, `bags`, `compartments`, `journeyItems`, `itemAllocations`, `inventoryEvents`, `checkpoints`, `checkpointVerifications`, `shoppingItems`, `journeyTasks`, `expenses`, `borrowRecords`, `documents`, `reminders`). |
| **CSV** | Single Journey | Mobile: `BackupService.exportJourneyCsv`<br>Web: `exportCsv` | Tabular inventory ledger per item: Name, Category (Mobile), Source, Unit, Priority (Mobile), Planned, Packed Outbound, Acquired On-the-Go, Consumed, Discarded, Lost, Active Available, Return Required (Mobile), Packed Return, Verified Home, and Lifecycle Status. |
| **PDF** | Single Journey | `BackupService.exportJourneyPdfBytes` | Printable A4 document (`pdf` package) with Journey header (name, trip type, status), **Packing List (From Home)** table, and **Return Checklist (Auto-Generated)** table. |
| **Plain Text** | Single Journey | `BackupService.exportJourneyPlainText` | Share-ready checklist divided into `PACKING LIST (FROM HOME)` (`[x]`/`[ ]`), `ON-THE-GO ACQUISITIONS`, and `RETURN CHECKLIST` (`[HOME]`/`[PACKED]`/`[ ]` with `(LOST: ...)` annotations). |
| **QR Opaque Tokens** | Per Bag | `Bag.qrToken` + `QrImageView` (`luggage_sheet.dart`) | Encodes **only** an opaque identifier (`TC-BAG-<bagId>`). Private item names, quantities, and values are never stored inside the QR payload. |

### Safe JSON Restore Validation

Before modifying local SQLite data, `BackupService.validateAndPreviewBackup` validates:
1. Valid JSON object structure with `app == "TravelChecklist"` and compatible `schemaVersion == 1`.
2. Presence of `journeys` and `journeyItems` arrays with valid required IDs/names.
3. Non-negative values for `plannedQty`, `packedOutboundQty`, `acquiredQty`, `consumedQty`, `discardedQty`, and `lostQty`.
4. Duplicate journey detection (`duplicateJourneyNames` preview) so the user can safely choose **skip existing** (`InsertMode.insertOrIgnore`) or **overwrite matching** (`InsertMode.insertOrReplace`) inside a single SQLite transaction (`restoreFromPreview`).
