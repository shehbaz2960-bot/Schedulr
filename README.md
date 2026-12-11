# Schedulr — Supabase edition

Technical single-CPU scheduling simulator (Android/web). This edition replaces the Phase 6 MySQL schema and Phase 7 Node/Express backend with hosted PostgreSQL, Supabase Auth and the Supabase Data API. The eight scheduling algorithms, simulation playback, Gantt chart, comparison charts, sequential process labels and offline test mode are retained. The original Phase 7 ZIP remains the MySQL backup; no existing database records were imported.

## 1. Create the database

1. Create a new Supabase project at https://supabase.com/dashboard. Choose a nearby available region and a strong database password. Wait for the project to be ready; never put the database password into Flutter.
2. In the project SQL Editor, create a new query. Open `supabase/migrations/001_initial_schema.sql` in VS Code, copy its **contents** into the SQL Editor and run the entire script once. It creates nine public tables, row-level security policies and two workspace RPCs in a single transaction. If the import fails, inspect the error before trying again; do not drop existing tables.
3. Run `supabase/tests/01_schema_checks.sql`. Expect nine PASS table rows and one PASS RPC check in separate results. Optionally run `02_workspace_isolation.sql` in its entirety: it inserts temporary Auth fixtures, tests real role policies and workspace behavior, then rolls back. Do not run individual lines of that fixture script.
4. In Table Editor, confirm the nine public tables have RLS enabled. Supabase Auth manages its own internal tables; do not create a public password, OTP or session table.

## 2. Configure Supabase Auth

Enable the Email provider, email/password sign-up, and **Confirm email** in Authentication settings. Set the minimum password length to eight or more. The app supports six-digit signup confirmation codes. To use these with real testers, configure custom SMTP under Authentication settings (e.g. a transactional provider and a verified sender). In Email Templates -> Confirm signup use a simple template containing `{{ .Token }}` rather than a confirmation link; set email OTP expiration to 300 seconds if available and keep the OTP length at six. New free projects using the default provider may not be able to customize templates. Default SMTP is restricted to project-team email addresses; it cannot serve arbitrary APK testers. See https://supabase.com/docs/guides/auth/auth-smtp and https://supabase.com/docs/guides/auth/auth-email-templates.

For the first database/SDK smoke test, you can create a test user in Authentication -> Users with a confirmed email (only for your own testing), then sign in with that account. Do not turn off email confirmation for the final build. This release includes the basic sign-in, signup, code verification, resend and sign-out screens, not password recovery or profile editing yet.

## 3. Configure Flutter

From the project root, in Windows PowerShell:

```powershell
flutter pub get
flutter analyze
flutter test
Copy-Item supabase.config.example.json supabase.config.json
code supabase.config.json
```

Get the project URL and **publishable** key (starts with `sb_publishable_`) from the project's Connect panel or Settings -> API Keys. Replace both placeholders and save. Do not put `sb_secret_`, service-role keys, SMTP credentials, database passwords, or access tokens in the app. The example configuration intentionally contains no credentials. The generated `supabase.config.json` is ignored by Git; the publishable key is intended for clients, and RLS is the security boundary.

```powershell
flutter run -d chrome --dart-define-from-file=supabase.config.json
```

Running `flutter run -d chrome` **without** defines starts the original offline mock-data mode for regression tests. A configured build starts the authentication gate and requires a session. If a configuration value is invalid, it displays an initialization error. For future APK builds use `flutter build apk --release --dart-define-from-file=supabase.config.json` (release signing and device testing still pending).

## 4. Test cloud integration

- Sign in with the confirmed test user. A new account starts with the five sample processes until its first cloud save.
- Edit, add or delete processes. Use **Save** in the cloud toolbar to commit the working list. Reload loads the last saved list and clears simulation/comparison state; it asks before discarding unsaved changes. Save preserves existing stable database IDs, with P1/P2 labels derived from list order. Saved empty lists remain empty.
- Close/reopen and sign in if needed. Confirm the saved list persists. Sign in on a second device with the same account, reload and check that the same data appears. Concurrent saves using the app are revision-checked; on conflict, reload first. There is no automatic sync or offline cache in this phase.
- Create a second test account. Confirm it cannot see the first account's list. Test deletion/renumbering, empty list, invalid combined burst time and failed network requests. Inspect database rows in Table Editor using your admin dashboard, not a privileged client key.
- After SMTP configuration, test real signup, invalid/expired code, resend and verification on a separate email address. Repeat all simulator tests and mobile layout tests.

## Schema and remaining scope

`profiles`, `user_preferences`, `scenarios`, `processes`, `simulation_batches`, `simulation_inputs`, `simulation_runs`, `simulation_metrics`, `gantt_segments` reference `auth.users` directly or through owned parents. RLS policies restrict all nine public tables to their owner. The workspace RPCs are security-invoker, granted only to authenticated users and use a transaction and revision checks. Original scheduling constraints and history relationships were translated from MySQL to PostgreSQL. Profiles/preferences and history tables are prepared but not wired into the UI yet; history save/restore, profile editing, password reset, export, secure-storage hardening, final APK signing, and full device testing remain later phases. History APIs should validate complete results and save atomically in a later phase; the prepared tables alone do not enforce all scheduling invariants or immutability. The current RPC checks revision for saves performed through the application; direct Data API writes to one's own rows are not revision-checked.

## Verification status

Source changes and archive were statically checked. No hosted Supabase project was created or modified, and Flutter/Dart/PostgreSQL were not available in the editing environment. Run the SQL tests and Flutter analyzer/tests locally before using the app. The original 111 Flutter tests remain unchanged; three serialization tests were added (114 expected, not yet executed). `flutter pub get` must update the existing lockfile to include the new SDK.
