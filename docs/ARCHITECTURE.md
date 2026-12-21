# Architecture — Repack (v1.0.5)

Repack is an **offline-first, Zero-Knowledge End-to-End Encrypted (E2EE)** travel checklist and belongings lifecycle manager built as a dual-client monorepo:

- **Mobile Client (`mobile/`)**: Flutter + Dart (`version: 1.0.5+6`) with local SQLite (`drift`) and Riverpod (`flutter_riverpod`) reactive state management.
- **Web Client & Sync Backend (`web/`)**: Next.js 15 App Router (`next ^15.3.0`, `react ^19.1.0`), Drizzle ORM (`drizzle-orm ^0.41.0`), and Neon PostgreSQL (`@neondatabase/serverless` / `pg`).

---

## 1. Monorepo Layout

```text
Travel Checklist/
├── mobile/
│   ├── assets/
│   │   └── repack_logo.png                 # Transparent in-app brand logo
│   ├── android/app/
│   │   ├── build.gradle.kts                # R8 minification, resource shrinking, ABI splits
│   │   └── src/main/
│   │       ├── AndroidManifest.xml         # repack:// deep-link CallbackActivity & permissions
│   │       └── res/                        # Adaptive launcher icon & legacy mipmaps
│   └── lib/
│       ├── main.dart                       # ProviderScope, PIN unlock gate, 4-tab NavigationBar
│       ├── app/
│       │   ├── providers.dart              # Riverpod providers & AppSettingsNotifier
│       │   └── theme.dart                  # AppColors & Material 3 light/dark themes
│       ├── core/
│       │   ├── constants/
│       │   │   ├── app_constants.dart      # Trip types, statuses, units, default categories
│       │   │   └── template_seeds.dart     # Built-in templates & starter library items
│       │   ├── domain/
│       │   │   └── inventory_math.dart     # InventoryQuantities, InventoryValidator, formatQty
│       │   ├── parsers/
│       │   │   └── bulk_item_parser.dart   # Multi-line/comma/unit bulk paste parser
│       │   ├── security/
│       │   │   └── e2ee_service.dart       # PBKDF2-SHA256 + AES-256-GCM crypto
│       │   └── smart/
│       │       └── smart_packing_rules.dart# Trip-type & duration packing suggestions
│       ├── data/
│       │   ├── local/
│       │   │   ├── database.dart           # Drift AppDatabase (22 SQLite tables)
│       │   │   └── database.g.dart         # Drift generated code
│       │   ├── backup/
│       │   │   └── backup_service.dart     # JSON archive, CSV, PDF, plain-text export/import
│       │   ├── notifications/
│       │   │   └── notification_service.dart# Local scheduled reminders
│       │   ├── repositories/
│       │   │   └── travel_repository.dart  # Offline-first mutations, checkpoints, reports
│       │   └── sync/
│       │       └── sync_service.dart       # Google OAuth, E2EE vault pull/merge/push
│       └── features/                       # UI screens & bottom sheets (journeys, checklists,
│                                           # luggage, checkpoints, library, modules, reminders, settings)
├── web/
│   ├── public/
│   │   ├── manifest.json                   # PWA manifest
│   │   ├── icon-192.png / icon-512.png     # PWA app icons
│   │   └── repack-logo.png                 # Transparent in-app logo
│   └── src/
│       ├── app/
│       │   ├── layout.tsx                  # Root layout & metadata
│       │   ├── page.tsx                    # SSR entry reading cookie session via getAuthenticatedUser()
│       │   └── api/                        # Next.js Route Handlers (Auth, Vault, Sync, Journeys)
│       ├── components/
│       │   └── TravelWebApp.tsx            # Client SPA shell, E2EE key unlock, full feature UI
│       ├── db/
│       │   ├── index.ts                    # PostgreSQL Pool + Drizzle instance
│       │   └── schema.ts                   # Drizzle ORM PostgreSQL schema (23 tables)
│       └── lib/
│           ├── auth.ts                     # bcryptjs + jose HS256 JWT & tc_session cookie
│           ├── constants.ts                # Shared web constants & built-in templates
│           ├── e2ee.ts                     # Web Crypto API PBKDF2-SHA256 + AES-256-GCM
│           ├── inventory.ts                # computeInventory, validateDispositionAction, formatQty
│           └── rbac.ts                     # TripRole (owner/admin/contributor/viewer) checks
└── docs/                                   # Architecture, schema, setup, testing, deployment docs
```

---

## 2. System & Data Flow Architecture

```mermaid
flowchart TB
    subgraph Mobile["Mobile App (Flutter + Dart)"]
        UI_M["Feature Screens & Sheets"]
        RP["Riverpod Providers (providers.dart)"]
        REPO["TravelRepository"]
        MATH_M["InventoryQuantities & Validator"]
        DRIFT["Drift SQLite (travel_checklist_v1.sqlite)"]
        E2EE_M["E2eeService (cryptography)"]
        SYNC_M["SyncService + BackupService"]
    end

    subgraph Web["Web App (Next.js 15 App Router)"]
        UI_W["TravelWebApp.tsx (Browser SPA)"]
        MATH_W["inventory.ts (computeInventory)"]
        E2EE_W["e2ee.ts (Web Crypto API)"]
        API["Route Handlers (/api/vault, /api/auth/*, /api/journeys/*, /api/sync)"]
        AUTH["auth.ts (HS256 JWT + bcryptjs)"]
    end

    subgraph Cloud["Neon PostgreSQL + OAuth"]
        PG_VAULT["users + encrypted_vaults (Ciphertext Only)"]
        PG_NORM["Normalized Trip & RBAC Tables"]
        GOOGLE["Google OAuth 2.0"]
    end

    UI_M --> RP --> REPO
    REPO --> MATH_M
    REPO --> DRIFT
    SYNC_M --> DRIFT
    SYNC_M --> E2EE_M
    SYNC_M -->|"HTTPS + Bearer JWT (AES-256-GCM Ciphertext)"| API

    UI_W --> MATH_W
    UI_W --> E2EE_W
    UI_W -->|"HTTPS + tc_session Cookie (AES-256-GCM Ciphertext)"| API

    API --> AUTH
    API --> PG_VAULT
    API --> PG_NORM
    API <-->|"OAuth 2.0 Authorization Code"| GOOGLE
```

---

## 3. Offline-First Mobile Architecture (Drift + Riverpod)

### 3.1 Reactive Provider Graph (`mobile/lib/app/providers.dart`)

The app boots inside `ProviderScope` in `mobile/lib/main.dart`. `TravelChecklistApp` initializes `NotificationService` on startup, enforces an optional local PIN screen (`_PinUnlockScreen`) when `appSettingsProvider.appPinCode` is configured, and mounts a 4-tab `IndexedStack` (`_RootNavigationShell`: **Journeys**, **Library**, **Reminders**, **Settings**).

Core Riverpod providers:
- `databaseProvider`: Singleton `AppDatabase` backed by `NativeDatabase.createInBackground` on `travel_checklist_v1.sqlite` (closed on dispose).
- `travelRepositoryProvider`: Wraps `AppDatabase` in `TravelRepository` for transactional SQLite reads/writes.
- `backupServiceProvider`: Wraps `AppDatabase` in `BackupService` for JSON/CSV/PDF/Plain-Text export and validated JSON restore.
- `notificationServiceProvider`: Manages `FlutterLocalNotificationsPlugin` and `timezone` scheduled reminders.
- `syncServiceProvider`: Combines `AppDatabase` and `BackupService` in `SyncService`.
- `appSettingsProvider` (`StateNotifierProvider<AppSettingsNotifier, AppSettingsState>`): Persists `themeMode`, `hapticFeedback`, `defaultCurrency`, `weightUnit`, `hideInactiveItems`, and `appPinCode` in `SharedPreferences`.
- Reactive `StreamProvider` streams: `journeysStreamProvider`, `categoriesStreamProvider`, `libraryItemsStreamProvider`, `templatesStreamProvider`, and `allRemindersStreamProvider`.

### 3.2 Local Persistence & Outbox Guarantees (`mobile/lib/data/local/database.dart`)

- **Client-Generated UUIDv4 Primary Keys**: Every record created offline receives a UUIDv4 (`Uuid().v4()`), avoiding primary-key collisions when syncing or merging backups across devices.
- **Soft Deletes & Optimistic Versioning**: Domain tables carry `version` (`int`, default `1`), `createdAt`, `updatedAt`, and `deletedAt` (nullable UTC timestamp).
- **Foreign Keys Enforced**: `AppDatabase.migration.beforeOpen` runs `PRAGMA foreign_keys = ON`. Child tables cascade on parent delete.
- **Transactional Audit Trail**: Every quantity change in `TravelRepository` executes inside `db.transaction(...)` and appends an immutable `inventory_events` row with `beforeSnapshotJson`, `afterSnapshotJson`, `quantityDelta`, and an `idempotencyKey`.
- **Undo Without Clobbering**: `TravelRepository.undoEvent(eventId)` reverses only the `quantityDelta` on the affected field (rather than blindly restoring the entire snapshot), preserving subsequent independent actions on other fields, then marks `isReversed = true` and writes an `'undo'` event.
- **Sync Queue & Conflict Storage**: `sync_outbox` queues pending operations (`entityType`, `entityId`, `operation`, `payloadJson`, `idempotencyKey`), and `sync_conflicts` stores diverged local/remote JSON payloads for explicit user review.

---

## 4. Next.js 15 App Router & Neon PostgreSQL Architecture (`web/`)

### 4.1 Server-Side Rendering & Browser Client

- **App Router Entry (`web/src/app/page.tsx`)**: Marked `export const dynamic = 'force-dynamic'`. Reads the `tc_session` HTTP-only cookie on the server via `getAuthenticatedUser()` (`web/src/lib/auth.ts`) and hydrates `<TravelWebApp initialUser={user} />`.
- **Client Workspace (`web/src/components/TravelWebApp.tsx`)**: Holds the decrypted `EncryptedVaultSnapshot` in React state (`snapshot`) along with the in-memory `CryptoKey` (`vaultKey`). Every mutation updates local state and calls `persistEncryptedSnapshot`, which encrypts the full JSON snapshot in the browser and pushes it to `PUT /api/vault`.
- **Database Pool (`web/src/db/index.ts`)**: Uses `pg.Pool` (`max: 10`) backed by `process.env.DATABASE_URL` and wrapped with `drizzle(pool, { schema })`.

### 4.2 API Route Surface (`web/src/app/api/**`)

| Endpoint | Methods | Purpose |
| :--- | :--- | :--- |
| `/api/health` | `GET` | Executes `SELECT 1` against Neon PostgreSQL and returns `{ ok: true, database: 'neon-postgresql' }`. |
| `/api/auth/register` | `POST` | Validates email/password (`>= 6` chars), hashes password via `bcryptjs` (cost `10`), generates 16-byte Base64 `e2eeSalt`, creates `users` row, and sets `tc_session` JWT cookie + JSON `token`. |
| `/api/auth/login` | `POST` | Verifies email/password (rejects Google-only accounts lacking `passwordHash`), signs 30-day `HS256` JWT via `jose`, and sets `tc_session` cookie + JSON `token`. |
| `/api/auth/me` | `GET`, `DELETE` | `GET` returns authenticated `{ user }`; `DELETE` clears `tc_session` cookie. |
| `/api/auth/google` | `GET` | Initiates Google OAuth 2.0 redirect with signed `HS256` `state` JWT (`platform`, `nonce`, 10m TTL). |
| `/api/auth/google/callback` | `GET` | Verifies `state` JWT, exchanges `code` with Google, fetches OIDC `userinfo`, upserts user, and routes to `repack://auth` (mobile) or `/` with cookie (web). |
| `/api/vault` | `GET`, `PUT` | Zero-Knowledge E2EE encrypted vault fetch/update (`e2eeSalt`, `e2eeVerifier`, `iv`, `ciphertext`, optimistic `version` check). |
| `/api/sync` | `POST` | Normalized bidirectional sync endpoint: deduplicates `sync_outbox_records` by `(userId, idempotencyKey)`, upserts journeys/bags/items/events with version conflict detection, and returns `remoteSnapshot`. |
| `/api/journeys` | `GET`, `POST` | Lists owned and shared journeys with computed item stats (`homeCount`, `packedCount`, `acquiredCount`) or creates a journey with destinations/companions. |
| `/api/journeys/[id]` | `GET`, `PATCH`, `DELETE` | Reads full journey graph (with `getUserRoleForJourney` RBAC), updates journey fields, or soft-deletes (requires `canAdminJourney`). |
| `/api/journeys/[id]/items` | `POST`, `PATCH`, `DELETE` | Creates packing/on-the-go/bulk items, executes lifecycle actions (`toggle_outbound`, `consumed`, `lent`, `undo_event`, etc.) using `computeInventory`/`validateDispositionAction`, or soft-deletes items. |
| `/api/journeys/[id]/modules` | `POST` | Handles luggage (`bag`, `allocate_bag`), `checkpoint` / `checkpoint_verify`, `shopping` / `shopping_purchase`, `task` / `task_toggle`, `expense`, and trip collaborator `invite` tokens. |
| `/api/invitations/accept` | `POST` | Validates invitation `token`, expiry, and optional email restriction, then inserts into `trip_memberships`. |

### 4.3 Authentication & RBAC (`web/src/lib/auth.ts`, `web/src/lib/rbac.ts`)

- **Dual Credential Transport**: `getAuthenticatedUser(req)` accepts either `Authorization: Bearer <token>` (used by the Flutter mobile client) or the `tc_session` HTTP-only cookie (`SameSite=Lax`, `30d` maxAge, `Secure` in production, used by the Next.js web client).
- **JWT Signing**: Uses `jose` (`HS256`, `30d` expiration) signed with `process.env.JWT_SECRET || process.env.AUTH_SECRET`.
- **Trip Roles (`TripRole`)**: `owner`, `admin`, `contributor`, `viewer`. `canWriteJourney` permits `owner | admin | contributor`; `canAdminJourney` permits `owner | admin`.

---

## 5. Zero-Knowledge Client-Side E2EE Architecture

Both Mobile (`mobile/lib/core/security/e2ee_service.dart` using `package:cryptography`) and Web (`web/src/lib/e2ee.ts` using browser `crypto.subtle`) implement **byte-for-byte identical** cryptography so encrypted vaults interoperate seamlessly across Android and Web.

### 5.1 Cryptographic Primitives

| Component | Specification | Mobile (`E2eeService`) | Web (`e2ee.ts`) |
| :--- | :--- | :--- | :--- |
| **KDF** | `PBKDF2-HMAC-SHA256`, `100,000` iterations, `256`-bit key | `Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 100000, bits: 256)` | `crypto.subtle.deriveKey({ name: 'PBKDF2', iterations: 100000, hash: 'SHA-256' }, ...)` |
| **Salt** | `16` random bytes, Base64-encoded | `generateSaltBase64()` (`Random.secure()`) | `generateSaltBase64()` (`crypto.getRandomValues`) |
| **Cipher** | `AES-256-GCM` | `AesGcm.with256bits()` | `{ name: 'AES-GCM', length: 256 }` |
| **Nonce / IV** | `12` random bytes per encryption, Base64-encoded | 12 bytes via `Random.secure()` | 12 bytes via `crypto.getRandomValues` |
| **Ciphertext Layout** | `Base64(ciphertext \|\| 16-byte GCM auth tag)` | Concatenates `secretBox.cipherText + secretBox.mac.bytes` | `crypto.subtle.encrypt` natively appends 16-byte tag |
| **Key Verifier** | Encrypted constant string `'REPACK_KEY_OK'` stored as JSON `{"iv":"...","ciphertext":"..."}` | `createKeyVerifier` / `verifyKeyAgainstVerifier` | `createKeyVerifier` / `verifyKeyAgainstVerifier` |

### 5.2 Server-Side Plaintext Rejection & Optimistic Versioning

1. **Zero-Knowledge Guarantee**: The user's encryption passphrase (minimum 6 characters) and derived 256-bit `CryptoKey` / `SecretKey` **never** leave the client device. Neon PostgreSQL stores only `users.e2ee_salt`, `users.e2ee_verifier`, and `encrypted_vaults.{iv, ciphertext, alg, kdf, version}`.
2. **Plaintext Guard (`PUT /api/vault`)**: The server explicitly rejects payloads whose `ciphertext` starts with `{` or `[` (`HTTP 400: Plaintext JSON rejected. Client-side AES-256-GCM ciphertext is required.`).
3. **Optimistic Concurrency & Conflict Flow**:
   - `PUT /api/vault` accepts `expectedVersion`. If `existing.version > body.expectedVersion`, the server refuses the overwrite and returns **HTTP `409 Conflict`** with `{ error, serverVersion, vault }`.
   - On **Mobile** (`SyncService.syncEncryptedVault`), sync always follows a **Pull -> Verify Key -> Decrypt -> Merge -> Encrypt -> Push** pipeline:
     1. `GET /api/vault` retrieves `e2eeSalt`, `e2eeVerifier`, and `vault`.
     2. Locally derives the 256-bit key via PBKDF2-SHA256 and checks it against `e2eeVerifier` (`REPACK_KEY_OK`). Incorrect passphrases abort before touching local SQLite.
     3. If a remote `vault` exists, decrypts its JSON locally, validates it via `backupService.validateAndPreviewBackup`, and merges it into Drift SQLite via `backupService.restoreFromPreview(preview, skipExisting: false)` without wiping local records.
     4. Serializes the updated local snapshot via `backupService.buildJsonBackup()`, encrypts it locally with a fresh 12-byte IV, and sends `PUT /api/vault` with `expectedVersion`.
     5. Marks pending `sync_outbox` rows as `syncedAt = now` and persists `sync_vault_version`.
   - On **Web** (`TravelWebApp.tsx`), if `PUT /api/vault` returns `409`, the UI surfaces a conflict toast (`"Newer vault version on server — tap Refresh to sync"`) so the user pulls and decrypts the newer remote state instead of overwriting it.

### 5.3 E2EE Vault Sync Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant Client as Mobile (E2eeService + SyncService) / Web (e2ee.ts)
    participant API as Next.js /api/vault
    participant DB as Neon PostgreSQL (users, encrypted_vaults)

    User->>Client: Enter E2EE passphrase (>= 6 chars)
    Client->>API: GET /api/vault (Bearer JWT or tc_session cookie)
    API->>DB: Query users(e2ee_salt, e2ee_verifier) & encrypted_vaults
    DB-->>API: Salt, verifier, { iv, ciphertext, version }
    API-->>Client: 200 OK (ciphertext metadata)

    Client->>Client: deriveMasterKey(passphrase, e2eeSalt) [PBKDF2-SHA256, 100k]
    alt e2eeVerifier exists
        Client->>Client: Decrypt e2eeVerifier -> verify == "REPACK_KEY_OK"
        Note right of Client: Aborts locally if passphrase is wrong
    end

    opt Remote vault exists
        Client->>Client: AES-256-GCM decrypt(iv, ciphertext, key)
        Client->>Client: Validate & merge into local state / Drift SQLite
    end

    Client->>Client: Generate fresh 12-byte IV & AES-256-GCM encrypt(snapshotJson, key)
    Client->>API: PUT /api/vault { iv, ciphertext, e2eeSalt, e2eeVerifier?, expectedVersion }
    API->>API: Reject if ciphertext begins with "{" or "[" (400)
    API->>DB: Check existing.version > expectedVersion
    alt Version conflict
        API-->>Client: 409 Conflict { serverVersion, vault }
    else Version matches or first upload
        API->>DB: Upsert encrypted_vaults (version + 1)
        API-->>Client: 200 OK { version, updatedAt }
    end
```

---

## 6. Google OAuth 2.0 Web & Mobile Callback Flow

Repack uses a **server-mediated OAuth 2.0 Authorization Code flow** routed through Next.js so a single registered Google redirect URI (`/api/auth/google/callback`) serves both the Web app and the Android app:

1. **Initiation (`GET /api/auth/google?platform=web|mobile`)**:
   - Mobile (`SyncService.signInWithGoogle`) calls `FlutterWebAuth2.authenticate(url: '$cleanUrl/api/auth/google?platform=mobile', callbackUrlScheme: 'repack')` using Chrome Custom Tabs.
   - Web navigates to `/api/auth/google?platform=web`.
   - The server signs a 10-minute `HS256` JWT `state` containing `{ platform, nonce }` and redirects to `https://accounts.google.com/o/oauth2/v2/auth` with `scope=openid email profile`, `response_type=code`, and `prompt=select_account`.
2. **Callback (`GET /api/auth/google/callback`)**:
   - Verifies the `HS256` `state` JWT to recover `platform`.
   - Exchanges `code` at `https://oauth2.googleapis.com/token` using `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET`.
   - Fetches verified email/sub/name/picture from `https://openidconnect.googleapis.com/v1/userinfo`.
   - Upserts the `users` row in Neon PostgreSQL (matching by `google_sub` or `email`, provisioning a 16-byte `e2ee_salt` if absent) and signs a 30-day `HS256` app session JWT (`signAuthToken`).
3. **Platform Handoff**:
   - **Mobile (`platform === 'mobile'`)**: Redirects to `repack://auth?token=<jwt>&email=<email>&name=<name>`. Android intercepts `repack://` via `com.linusu.flutter_web_auth_2.CallbackActivity` declared in `mobile/android/app/src/main/AndroidManifest.xml`, and `SyncService` persists the token in `SharedPreferences`.
   - **Web (`platform === 'web'`)**: Sets the `tc_session` HTTP-only cookie and redirects to `/`.

```mermaid
sequenceDiagram
    autonumber
    participant App as Mobile (FlutterWebAuth2) or Web Browser
    participant Auth as /api/auth/google & /callback
    participant Google as Google OAuth 2.0 + OIDC
    participant PG as Neon PostgreSQL (users)

    App->>Auth: GET /api/auth/google?platform=mobile|web
    Auth->>Auth: Sign HS256 state JWT { platform, nonce } (10m)
    Auth-->>App: 302 Redirect to accounts.google.com (openid email profile)
    App->>Google: User consents & selects Google account
    Google-->>Auth: 302 Redirect /api/auth/google/callback?code=...&state=...
    Auth->>Auth: Verify HS256 state JWT
    Auth->>Google: POST /token (exchange code) + GET /userinfo
    Google-->>Auth: Verified sub, email, name, picture
    Auth->>PG: Upsert users row & ensure e2ee_salt exists
    Auth->>Auth: Sign 30-day HS256 app JWT

    alt platform == "mobile"
        Auth-->>App: 302 repack://auth?token=...&email=...&name=...
        App->>App: CallbackActivity returns token to SyncService
    else platform == "web"
        Auth-->>App: 302 / (Set-Cookie: tc_session=...; HttpOnly; SameSite=Lax)
    end
```

---

## 7. Inventory Math & Selective Checkpoint Split Resolution

### 7.1 Unified 3-List Inventory Model

Instead of storing separate item tables for Packing, On-the-Go, and Return lists—which causes drift when items are partially consumed or purchased mid-trip—Repack stores one unified `journey_items` row per item and derives all 3 views deterministically via `InventoryQuantities` (`mobile/lib/core/domain/inventory_math.dart`) and `computeInventory` (`web/src/lib/inventory.ts`):

$$\text{totalAcquiredInventory} = \text{packedOutboundQty} + \text{acquiredQty}$$

$$\text{disposedOrGoneQty} = \text{consumedQty} + \text{discardedQty} + \text{giftedQty} + \text{leftBehindQty} + \text{returnedToOwnerQty}$$

$$\text{availableActiveQty} = \max\left(0,\; \text{totalAcquiredInventory} - \text{disposedOrGoneQty} - \text{lostQty}\right)$$

$$\text{inHandQty} = \max\left(0,\; \text{availableActiveQty} - \text{lentQty}\right)$$

$$\text{returnChecklistQty} = \begin{cases} 0 & \text{if } \text{returnRequirement} = \text{'not\_required'} \\ \text{availableActiveQty} & \text{otherwise} \end{cases}$$

Dispositions (`consumed`, `discarded`, `gifted`, `left_behind`, `returned_to_owner`, `lost`, `lent`) are guarded by `InventoryValidator.validateDisposition` (Mobile) and `validateDispositionAction` (Web) so a disposition cannot exceed `inHandQty`, while `recovered` cannot exceed `lostQty` and `recovered_from_borrower` cannot exceed `lentQty`. After any disposition, `packedReturnQty` and `verifiedHomeQty` are clamped to `returnChecklistQty`.

### 7.2 Selective Checkpoint Split Resolution (`SelectiveCheckpointScope` & `_resolveCheckpointTargets`)

Travelers often do a **full repack** at hotel checkout, or a **selective / fresh-up repack** at a transit stop where only specific bags (e.g., `Backpack` or `Toiletry Pouch`) are opened while the main suitcase stays zipped. If an item is split across two bags (e.g., 2 pairs of socks in `Backpack` and 3 pairs in `Main Suitcase`), a fresh-up checkpoint for `Backpack` must expect **2 pairs**, not 5.

- **Scope Storage (`SelectiveCheckpointScope` in `mobile/lib/data/repositories/travel_repository.dart`)**:
  - Serialized inside `checkpoints.notes` using the marker `__SELECTIVE_SCOPE__:`:
    `<optional display notes>\n__SELECTIVE_SCOPE__:{"bags":["<bagId>"],"items":["<itemId>"]}`
  - On Web (`TravelWebApp.tsx`), stored directly on `CheckpointRow` as `selectiveBagIds?: string[]` and `selectiveItemIds?: string[]`.
- **Target Resolution (`_resolveCheckpointTargets` on Mobile / `resolveItemsForCp` on Web)**:
  1. Loads all non-deleted `journey_items` with `availableActiveQty > 1e-6`.
  2. If `!scope.isSelective` (both `bagIds` and `itemIds` are empty), returns every active item with `expectedQty = availableActiveQty`.
  3. If selective:
     - Queries active `item_allocations` where `bagId IN scope.bagIds` and sums `quantity` per `journeyItemId` into `splitQtyByItem`.
     - If an active item is explicitly listed in `scope.itemIds`, it expects the full `availableActiveQty`.
     - Otherwise, if the item appears in `splitQtyByItem`, it expects `min(availableActiveQty, splitQtyByItem[item.id])` (only included if `> 1e-6`).
- **Historical Integrity (`syncPendingCheckpointItems`)**:
  - Uncompleted checkpoints (`completedAt == null`) dynamically re-run `_resolveCheckpointTargets` so newly packed/acquired items appear and consumed/out-of-scope items are soft-deleted from `checkpoint_verifications`.
  - Completed checkpoints (`completedAt != null`) are **immutable historical snapshots** and are never altered by later trip mutations.

```mermaid
flowchart LR
    CP["Checkpoint (notes)"] --> PARSE["SelectiveCheckpointScope.parse(notes)"]
    PARSE -->|"bags == [] and items == []"| FULL["Full Repack: expectedQty = availableActiveQty"]
    PARSE -->|"bags or items non-empty"| SEL["Selective / Fresh-up Repack"]
    SEL --> ALLOC["Sum item_allocations.quantity where bagId IN scope.bagIds"]
    ALLOC --> ITEM_MATCH{"Item in scope.itemIds?"}
    ITEM_MATCH -->|"Yes"| AVAIL["expectedQty = availableActiveQty"]
    ITEM_MATCH -->|"No"| BAG_MATCH{"Item in splitQtyByItem?"}
    BAG_MATCH -->|"Yes"| MIN_QTY["expectedQty = min(availableActiveQty, splitQtyByItem[item.id])"]
    BAG_MATCH -->|"No"| SKIP["Excluded from unopened bags"]
```

---

## 8. Adaptive Launcher Icon & Transparent In-App Logo Setup

Repack separates its Android launcher icon layers from its transparent in-app brand mark so both Android adaptive masks and dark/light app surfaces render cleanly without boxed borders:

### 8.1 Android Adaptive Launcher Icon (`mobile/android/app/src/main/res/`)

- **Manifest (`AndroidManifest.xml`)**: References `android:icon="@mipmap/ic_launcher"` and `android:roundIcon="@mipmap/ic_launcher_round"`.
- **Adaptive Definitions (API 26+)**:
  - `mipmap-anydpi-v26/ic_launcher.xml` and `mipmap-anydpi-v26/ic_launcher_round.xml` both declare an `<adaptive-icon>` composed of:
    - `<background android:drawable="@drawable/ic_launcher_background"/>`
    - `<foreground android:drawable="@drawable/ic_launcher_foreground"/>`
- **Background Layer**:
  - `drawable/ic_launcher_background.xml` renders a solid `#FFFFFF` rectangle (`values/colors.xml` also defines `ic_launcher_background` as `#FFFFFF`).
- **Foreground & Legacy Density Assets**:
  - `drawable-mdpi|hdpi|xhdpi|xxhdpi|xxxhdpi/ic_launcher_foreground.png` contain the centered foreground artwork padded for Android's adaptive safe zone.
  - `mipmap-mdpi|hdpi|xhdpi|xxhdpi|xxxhdpi/ic_launcher.png` provide pre-API 26 fallback icons.

### 8.2 Transparent In-App Logo (Mobile & Web)

- **Mobile (`mobile/assets/repack_logo.png`)**: Declared in `mobile/pubspec.yaml` under `flutter.assets` and rendered directly with a transparent background in `JourneysScreen` (`width: 34, height: 34` in the top `AppBar`) and `SettingsScreen` (`width: 46, height: 46` in the Zero-Knowledge Sync card).
- **Web (`web/public/repack-logo.png`)**: Rendered as `<img src="/repack-logo.png" className="... object-contain" />` across sign-in, vault unlock, header, and lock screens in `web/src/components/TravelWebApp.tsx`, while `web/public/manifest.json` configures `icon-192.png` and `icon-512.png` (`background_color: "#090e14"`, `theme_color: "#00a8e8"`).
