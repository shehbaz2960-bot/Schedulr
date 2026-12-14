# Schedulr Device Pairing Wizard

This update adds the same Windows-device pairing flow to Flutter Web and Android. A signed-in user creates a short-lived one-time code in **System Monitor → Connect Windows PC**. The Windows agent redeems the code without asking for the user's Schedulr email or password.

## Security design

- The app can create a pairing code only for the authenticated account (`auth.uid()`).
- Codes contain 16 hexadecimal characters (64 bits), expire after five minutes, and are single-use.
- Only a SHA-256 digest is stored in the private database schema.
- Issuing another code invalidates the account's previous unused code and is limited to one issuance per 30 seconds.
- The agent exchanges the code through a narrowly scoped `SECURITY DEFINER` RPC granted to the Supabase `anon` role. The RPC returns a random device-specific token once.
- The agent stores that token in Windows Credential Manager. It never asks for or stores the user's Schedulr password.
- Pairing a new computer replaces the existing computer for the account and rotates its device token. This release supports one Windows computer per account.
- The device token is not exposed in the readable monitoring row. Telemetry continues to use the existing `publish_monitoring_snapshot` RPC.
- The agent is read-only and does not accept remote commands.

## Apply the database migration

Run the complete file in Supabase SQL Editor:

```text
supabase/migrations/006_device_pairing_codes.sql
```

Then run the complete security test script:

```text
supabase/tests/07_device_pairing_codes.sql
```

Expected result: one `PASS` row. The test runs inside a transaction and rolls back its fixture user, pairing code, device and credential.

## Flutter checks

From the repository root:

```powershell
flutter pub get
dart format lib test
flutter analyze
flutter test test/device_pairing_test.dart test/monitoring_test.dart --timeout 60s
```

No new Flutter package is required.

## Pair a Windows computer in the current developer build

1. Sign in to Schedulr on the web app or Android app.
2. Open **System Monitor → Connect Windows PC**.
3. Enter a device name and generate the code. Keep the screen open; it checks for pairing automatically.
4. On the Windows computer, ensure the agent dependencies are installed and the repository root contains `supabase.config.json` with the Supabase project URL and publishable key.
5. Run this in PowerShell from the repository root:

```powershell
.\monitor_agent\.venv\Scripts\python.exe monitor_agent\cloud_agent.py pair
```

6. Type `YES` to consent and paste the one-time code when prompted. Input is hidden.
7. After the app reports that the device is paired, start telemetry:

```powershell
.\monitor_agent\.venv\Scripts\python.exe monitor_agent\cloud_agent.py run --share-process-list
```

The dashboard reports the device online after its first accepted telemetry upload.

## Packaging boundary

This is the pairing flow for the current developer build. The final Windows installer still needs to bundle the Python agent and the public Supabase project URL/publishable key (never a service-role or secret key), and provide a friendly installer/launcher. The pairing wizard itself is available in both Flutter Web and Android; users still need a Windows agent on the computer being monitored.
