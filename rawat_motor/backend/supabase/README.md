# Supabase setup for Rawatin

This folder contains the first cloud-data schema for account-based vehicle
sync. Flutter can use Supabase Auth when configured, but vehicle sync is not yet
implemented.

## What the initial schema stores

The `public.vehicles` table stores one row per vehicle and account:

- `user_id`: Supabase Auth user ID; ownership is enforced by Row Level Security.
- `local_id`: the existing Rawatin vehicle ID, unique within an account.
- `profile`: the vehicle profile JSON from the app.
- `maintenance`: the vehicle's maintenance/odometer JSON.
- `pitmate_memory`: a reserved JSON object for future vehicle-specific PitMate
  notes; it starts empty and is not used by the app yet.

Profile photos and trip route files currently live as local files, so they are
not transferred by this schema. They need a separate storage/sync design before
claiming complete cross-device backup.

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
Cloud Auth does not yet sync vehicle or maintenance data. Do not delete or
reset local app data: a later sync step must safely import existing vehicles.
