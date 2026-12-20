# Setup, Development, and Testing Guide

## Prerequisites

- **Phase 1 (Mobile)**: Flutter 3.44+ (Dart 3.12+), Android SDK (for APK builds)
- **Phase 2 (Web & Backend)**: Node.js 20+ (tested on v26.13.0), npm, Neon PostgreSQL database, Vercel CLI (for web hosting)

---

## Phase 1: Mobile App (`/mobile`)

### 1. Install dependencies & generate Drift database code
```powershell
cd mobile
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

### 2. Run static analysis & automated tests
```powershell
dart analyze
flutter test --no-pub
```

### 3. Build Android Release APK
```powershell
flutter build apk --release --no-pub
```
Output APK path: `mobile/build/app/outputs/flutter-apk/app-release.apk`

---

## Phase 2: Synchronized Web App & Neon Backend (`/web`)

### 1. Environment Configuration
Create `web/.env.local` (or pull via Neon CLI):
```env
DATABASE_URL="postgresql://...pooler.../neondb?sslmode=require"
DATABASE_URL_UNPOOLED="postgresql://.../neondb?sslmode=require"
JWT_SECRET="replace-with-random-64-char-secret"
```

### 2. Push Drizzle Schema to Neon PostgreSQL
```powershell
cd web
npm install
npm run db:push
```

### 3. Run Backend Tests & Build
```powershell
npm test
npm run build
npm run dev
```
