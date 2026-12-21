# Setup, Development, and Testing Guide

This guide covers local setup, code generation, automated testing, production builds, and Android device testing for **Repack** (`v1.0.5+6` mobile / `v1.0.5` web).

---

## 1. Prerequisites

### Mobile (`/mobile`)

| Requirement | Version / Notes | Windows | macOS |
| :--- | :--- | :--- | :--- |
| **Flutter SDK** | Flutter 3.44+ (Dart SDK `^3.12.0` per `mobile/pubspec.yaml`) | Supported | Supported |
| **Java JDK** | **JDK 17** (`JavaVersion.VERSION_17` in `mobile/android/app/build.gradle.kts`) | Required | Required |
| **Android SDK** | `compileSdk = 36`, Android Build-Tools, and Platform-Tools (`adb`) | Required | Required |
| **Xcode** | Only required if building for iOS | Not supported | Optional |

### Web & Sync Backend (`/web`)

| Requirement | Version / Notes | Windows | macOS |
| :--- | :--- | :--- | :--- |
| **Node.js & npm** | Node.js 20+ (Next.js `^15.3.0`, React `^19.1.0`, TypeScript `^5.8.2`) | Supported | Supported |
| **PostgreSQL** | Neon PostgreSQL project (`travel-checklist`) | Cloud | Cloud |
| **Vercel CLI** | `npx vercel` (for production deployments) | Optional | Optional |

---

## 2. Mobile App Setup (`/mobile`)

### Install Dependencies & Generate Drift Code

Repack uses **Drift** (`drift: ^2.24.0`, `drift_dev: ^2.24.0`) for its local SQLite schema in `mobile/lib/data/local/database.dart`, generating `database.g.dart` via `build_runner`.

**Windows (PowerShell):**

```powershell
cd mobile
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

**macOS / Linux:**

```bash
cd mobile
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

### Windows-Specific Build & Tooling Notes

1. **Clearing `ios/Flutter/ephemeral` on Windows:**
   If you pull changes or switch branches from macOS where `mobile/ios/Flutter/ephemeral/` was populated, Flutter tooling on Windows can fail on stale iOS ephemeral artifacts or symlinks. Remove that directory before running `flutter` commands:

   ```powershell
   Remove-Item -Recurse -Force "mobile\ios\Flutter\ephemeral" -ErrorAction SilentlyContinue
   ```

2. **Gradle Daemon Lock Notes (Repeated Builds on Windows):**
   `mobile/android/gradle.properties` allocates `-Xmx4G` (`-XX:MaxMetaspaceSize=2G`) and sets `kotlin.incremental=false` and `kotlin.compiler.execution.strategy=in-process` for clean Kotlin/AGP builds. When running repeated `flutter build apk` or `flutter test` commands on Windows, a lingering Gradle daemon can hold file locks on `mobile/build/` or `.gradle/`. If a build fails with a file-lock error, stop the daemon and retry:

   ```powershell
   cd mobile\android
   .\gradlew --stop
   cd ..\..
   ```

---

## 3. Web App & Sync Backend Setup (`/web`)

### Environment Variables (`web/.env.local`)

Create `web/.env.local` for local development (or pull managed variables via Neon / Vercel CLI). **Never commit `.env.local` or real secrets to version control** (`web/.gitignore` excludes `.env*`).

Required and optional environment variable **names**:

| Variable Name | Purpose |
| :--- | :--- |
| `DATABASE_URL` | Neon PostgreSQL **pooled** connection string used by Next.js serverless routes (`web/src/db/index.ts`). |
| `DATABASE_URL_UNPOOLED` | Neon PostgreSQL **direct (unpooled)** connection string used by `drizzle-kit push` (`web/drizzle.config.ts`). |
| `JWT_SECRET` | Signing key for 30-day HMAC-SHA256 (`HS256`) session JWTs and 10-minute Google OAuth `state` tokens (`web/src/lib/auth.ts`). `AUTH_SECRET` is also checked as a fallback. |
| `GOOGLE_CLIENT_ID` | Google OAuth 2.0 Web Client ID (`web/src/app/api/auth/google/route.ts` and `callback/route.ts`). |
| `GOOGLE_CLIENT_SECRET` | Google OAuth 2.0 Web Client Secret (`web/src/app/api/auth/google/callback/route.ts`). |
| `NODE_ENV` | Standard runtime mode (`development` or `production`; controls `Secure` session cookie flag). |

> [!NOTE]
> When linking via Neon CLI or Vercel CLI, auxiliary metadata variables such as `NEON_BRANCH`, `NEON_BRANCH_ID`, `NEON_FUNCTION_HOST_SUFFIX`, and `VERCEL_OIDC_TOKEN` may also appear in `.env.local`. Do not hardcode or share any of their values.

### Install Dependencies & Push Drizzle Schema

```powershell
cd web
npm install
npm run db:push
```

`npm run db:push` runs `drizzle-kit push` using `web/drizzle.config.ts` (`schema: './src/db/schema.ts'`, `dialect: 'postgresql'`).

---

## 4. Running Automated Tests & Builds

### Web Tests & Production Build (`/web`)

The Web test suite uses Node's built-in test runner via `tsx` (`tsx --test src/lib/__tests__/*.test.ts` in `web/package.json`) and covers **3 automated tests**:

| Test File | Tests Covered |
| :--- | :--- |
| `web/src/lib/__tests__/e2ee.test.ts` | **1 test:** `Zero-Knowledge E2EE encrypts/decrypts and rejects wrong passphrase` (PBKDF2 key derivation, verifier check, AES-256-GCM encryption/decryption, wrong-passphrase rejection). |
| `web/src/lib/__tests__/inventory.test.ts` | **2 tests:** `Noodles inventory lifecycle: 5 packed + 3 acquired - 4 consumed - 1 discarded = 3 return` and `Lost items remain flagged as unresolved obligations and never silently disappear`. |

Run tests, linter, production build, and local dev server:

```powershell
cd web
npm test        # Runs 3 tests via tsx --test src/lib/__tests__/*.test.ts
npm run lint    # ESLint check
npm run build   # Next.js 15 production build (next build)
npm run dev     # Starts local Next.js dev server at http://localhost:3000
```

### Mobile Static Analysis & Tests (`/mobile`)

Run Dart static analysis and the **10 automated Flutter tests** in `mobile/test/widget_test.dart`:

```powershell
cd mobile
dart analyze
flutter test --no-pub
```

#### Test Inventory (`mobile/test/widget_test.dart` — 10 Tests Total)

1. **Core 3-List & Inventory Lifecycle Rules (6 tests):**
   - `Noodles scenario: 5 packed + 3 acquired - 4 consumed - 1 discarded = 3 return`
   - `Independent outbound, return packing, and verified-home confirmations`
   - `Lost/recover, lend/retrieve, and borrow/return lifecycles`
   - `Multi-bag quantity splitting and weight summary`
   - `Independent checkpoints preserve history after later purchases`
   - `Journey duplication, completion check, backup & invalid import rejection`
2. **Bulk Parser & Smart Rules (3 tests):**
   - `Parses multi-line checklist with units`
   - `Rule-based smart suggestions adapt to IV tour`
   - `Zero-Knowledge E2EE encrypts/decrypts and rejects wrong passphrase`
3. **Offline Boot Widget Test (1 test):**
   - `App boots offline without account`

---

## 5. Building & ADB Device Testing (Android)

### Build Split Release APKs

```powershell
cd mobile
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/app/outputs/symbols --no-pub
```

Generated APKs in `mobile/build/app/outputs/flutter-apk/`:
- `app-arm64-v8a-release.apk` (64-bit ARM — most modern Android devices)
- `app-armeabi-v7a-release.apk` (32-bit ARM — older Android devices)
- `app-x86_64-release.apk` (x86_64 emulators / Chromebooks)

### ADB Device Testing Workflow

1. **Enable USB Debugging** on your Android device (*Settings -> Developer options -> USB debugging*) and connect via USB.
2. **Verify device connection:**

   ```powershell
   adb devices
   ```

3. **Install the matching ABI APK directly:**

   ```powershell
   # Check device CPU ABI (usually arm64-v8a)
   adb shell getprop ro.product.cpu.abi

   # Install (or upgrade preserving local SQLite data)
   adb install -r mobile\build\app\outputs\flutter-apk\app-arm64-v8a-release.apk
   ```

4. **Run in debug/profile mode directly on device:**

   ```powershell
   cd mobile
   flutter run --no-pub
   ```

5. **Inspect runtime logs & deep-link auth callbacks:**

   ```powershell
   # Filter Flutter and Repack OAuth logs
   adb logcat -s flutter ActivityManager
   ```

   To verify the Android `repack://` OAuth intent filter (`com.linusu.flutter_web_auth_2.CallbackActivity` in `mobile/android/app/src/main/AndroidManifest.xml`), ensure Chrome or a Chromium-based browser is available for Custom Tabs, sign in from **Settings & Security -> Continue with Google**, and confirm the app resumes with your signed-in email.

6. **Reset local app storage for clean-slate testing:**

   ```powershell
   adb shell pm clear com.adithyen.travel_checklist
   ```
