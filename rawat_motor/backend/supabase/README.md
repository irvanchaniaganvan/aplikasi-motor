# Supabase setup for Rawatin

This folder contains the initial cloud-data schema for account-based vehicle
backup and a private Storage bucket for photos and service receipts. Flutter can
use Supabase Auth when configured. Vehicle/maintenance metadata syncs at login;
conflicting local/cloud vehicle IDs are left unchanged. PitMate preferences are
stored separately per Supabase account; chat history is not stored.

## What the initial schema stores

The `public.vehicles` table stores one row per vehicle and account:

- `user_id`: Supabase Auth user ID; ownership is enforced by Row Level Security.
- `local_id`: the existing Rawatin vehicle ID, unique within an account.
- `profile`: the vehicle profile JSON from the app.
- `maintenance`: the vehicle's maintenance/odometer JSON.
- `pitmate_memory`: a reserved JSON object for future vehicle-specific PitMate
  notes; it starts empty and is not used by the app yet.

`vehicle_attachments` stores private object references. The `rawatin-private`
bucket is private with per-user Storage policies. Photos/receipts are only
uploaded from the explicit **Unggah foto & nota ke cloud** action after the user
confirms that session's file list. Existing local files are never removed by
download. Trip route files and local account credentials are excluded.

## Initial project setup

1. Create a Supabase project and keep its database password private.
2. In **Authentication → Providers**, enable Email. For production, keep email
   confirmation enabled and configure the project's email delivery settings.
3. Open **SQL Editor → New query**, paste the contents of
   `001_initial_schema.sql`, and run it. The script grants the authenticated
   role read/insert privileges; RLS policies still scope rows to each user. It
   also creates the private `rawatin-private` bucket, attachment metadata table,
   and Storage/table policies. Re-running the script is intended to be safe.
4. Run `002_account_ai_preferences.sql` as a separate query. It creates the
   `account_ai_preferences` table with per-user RLS; running the migration is
   safe to repeat. It stores only the assistant name, response style, and
   response length, not email or chat history.
5. In **Project Settings → API**, note the project URL and the public
   `anon`/publishable key. These are client configuration values, not the
   database password or `service_role` key. Never put a `service_role` key in
   Flutter, source control, screenshots, or chat.

Run Flutter Auth locally with:

```powershell
flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

Without these values, Flutter keeps using the existing local demo account.
After applying `001_initial_schema.sql`, sign in to Rawatin. Vehicle and
maintenance records sync at login: local-only IDs are uploaded and cloud-only
IDs are imported; IDs present on both sides with different content are reported
and left unchanged. Use **Unggah foto & nota ke cloud** in the account menu to
review and approve the exact file list for an upload session. Login does not
upload files. Cloud attachments are downloaded after login only for the
authenticated owner, and local files are not overwritten. Sync is not real-time
after each edit. A failed request leaves local files intact. Do not delete or
reset local app data.
