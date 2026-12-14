# Supabase setup for Rawatin

This folder contains the first cloud-data schema for account-based vehicle
backup. Flutter can use Supabase Auth when configured. The app offers explicit
backup and restore actions; it does not sync automatically or overwrite
conflicting local/cloud vehicle IDs.

## What the initial schema stores

The `public.vehicles` table stores one row per vehicle and account:

- `user_id`: Supabase Auth user ID; ownership is enforced by Row Level Security.
- `local_id`: the existing Rawatin vehicle ID, unique within an account.
- `profile`: the vehicle profile JSON from the app.
- `maintenance`: the vehicle's maintenance/odometer JSON.
- `pitmate_memory`: a reserved JSON object for future vehicle-specific PitMate
  notes; it starts empty and is not used by the app yet.

Profile photos and trip route files currently live as local files, so they are
not transferred. Local photo paths and account demo credentials are excluded.
If a vehicle's `local_id` already exists in the account, its cloud row is left
unchanged by backup. Restore adds only IDs not already on device. This is not
full or automatic synchronization.

## Initial project setup

1. Create a Supabase project and keep its database password private.
2. In **Authentication → Providers**, enable Email. For production, keep email
   confirmation enabled and configure the project's email delivery settings.
3. Open **SQL Editor → New query**, paste the contents of
   `001_initial_schema.sql`, and run it. The script grants the authenticated
   role read/insert privileges; RLS policies still scope rows to each user.
4. In **Project Settings → API**, note the project URL and the public
   `anon`/publishable key. These are client configuration values, not the
   database password or `service_role` key. Never put a `service_role` key in
   Flutter, source control, screenshots, or chat.

Run Flutter Auth locally with:

```powershell
flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

Without these values, Flutter keeps using the existing local demo account.
After applying `001_initial_schema.sql`, sign in to Rawatin. The app syncs
vehicle and maintenance records at login: it uploads local-only IDs and imports
cloud-only IDs. If an ID exists on both sides with different content, it is
reported and left unchanged. Manual **Cadangkan ke cloud** and **Pulihkan dari
cloud** remain available. Sync is not real-time after each edit. Photos/receipts
and trips remain local; private Storage with explicit photo-upload consent is
not implemented yet. A failed request leaves local data untouched. Do not
delete or reset local app data.
