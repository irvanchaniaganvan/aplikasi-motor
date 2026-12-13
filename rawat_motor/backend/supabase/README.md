# Supabase setup for Rawatin

This folder contains the first cloud-data schema for account-based vehicle
backup. Flutter can use Supabase Auth when configured. The app currently offers
an explicit, one-way backup action; it does not download cloud data or overwrite
existing cloud rows.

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
unchanged. This is a backup foundation, not full synchronization or restore.

## Initial project setup

1. Create a Supabase project and keep its database password private.
2. In **Authentication → Providers**, enable Email. For production, keep email
   confirmation enabled and configure the project's email delivery settings.
3. Open **SQL Editor → New query**, paste the contents of
   `001_initial_schema.sql`, and run it.
4. In **Project Settings → API**, note the project URL and the public
   `anon`/publishable key. These are client configuration values, not the
   database password or `service_role` key. Never put a `service_role` key in
   Flutter, source control, screenshots, or chat.

Run Flutter Auth locally with:

```powershell
flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

Without these values, Flutter keeps using the existing local demo account.
After applying `001_initial_schema.sql`, sign in to Rawatin, open the account
menu, and choose **Cadangkan ke cloud**. If the schema is missing or a request
fails, the app reports failure and leaves device data untouched. Do not delete
or reset local app data; cloud restore, conflict resolution, photo storage, and
trip synchronization are not implemented yet.
