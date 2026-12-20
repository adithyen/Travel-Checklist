# Deployment, Backup & Synchronization Guide

## 1. Neon PostgreSQL Provisioning & Claiming

- Schema is defined in `web/src/db/schema.ts` and managed with Drizzle ORM (`drizzle-kit push`).
- If provisioned as a **Claimable Neon** project (`neon claim create`), claim it into your personal Neon account within 72 hours using the claim URL (`neon claim accept` in `web/`).

## 2. Vercel Deployment

1. Authenticate Vercel CLI (`npx vercel login`), or deploy a temporary claimable preview (`npx vercel deploy --temporary`).
2. Configure environment variables in Vercel Project Settings:
   - `DATABASE_URL` (Neon pooled connection string)
   - `DATABASE_URL_UNPOOLED` (Neon direct connection string)
   - `JWT_SECRET` (cryptographically strong secret)
3. Deploy production build from `web/`:
   ```powershell
   cd web
   npx vercel --prod
   ```

## 3. Mobile <-> Web Bidirectional Synchronization

1. Phase 1 works 100% offline in guest mode with zero account requirement.
2. When ready for cross-device sync, open **Settings -> Connect Web & Neon Sync Account** in the mobile app, enter your deployed Vercel Web URL (e.g. `https://your-app.vercel.app`), and sign in or register.
3. Choose **Upload existing offline journeys** to safely merge your local trips into Neon PostgreSQL without overwriting existing data.
4. Sync requests use idempotency keys (`sync_outbox` -> `sync_outbox_records`) so network retries never duplicate inventory events, and version/delete divergences are surfaced in `sync_conflicts` for manual resolution.

## 4. Local Backup, Restore & Export

- **Full JSON Backup** (`Settings -> Export Full Local Backup`): exports journeys, destinations, companions, categories, bags, compartments, items, allocations, inventory events, checkpoints, verifications, shopping items, tasks, expenses, borrow records, documents, reminders, library items, and custom templates with `schemaVersion: 1`.
- **Safe Restore**: `validateAndPreviewBackup` checks JSON structure, schema version, and non-negative quantity rules, previews duplicate journey IDs, and lets the user choose **Import New Only** or **Overwrite Matching**.
- **Journey Exports**: CSV spreadsheet, printable PDF checklist, plain text share, and single-journey JSON.

## 5. Known Limitations & Remaining Phase 2 Extensions

- **Image/PDF Binary Sync**: Document and receipt metadata syncs locally and in SQLite; binary cloud object storage (Neon Object Storage S3 buckets) can be wired to `/api/uploads` once the Neon project is claimed.
- **Optional Future Extensions**: Receipt OCR extraction, weather-forecast API packing hints, geofenced location reminders, and native OS home-screen widgets are modularized for future incremental additions without changing the core inventory ledger.
