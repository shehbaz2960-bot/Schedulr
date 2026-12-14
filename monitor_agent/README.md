# Schedulr Windows Monitoring Agent

The Windows agent is read-only. It collects Windows system metrics. When the user explicitly enables Task Monitor process sharing, it also uploads accessible process names, PIDs, start times, CPU, RAM and I/O rates. It does not collect file contents, command lines, passwords, file paths or network addresses, and it does not accept remote commands.

## Requirements

- Windows 10 or Windows 11
- Python 3.10+ for developer runs and builds
- A local `supabase.config.json` in the Schedulr repository root, containing the hosted Supabase URL and the project's **publishable** key

Never put a Supabase service-role key or secret key in this agent. The project URL and publishable key are public client configuration, not privileged credentials.

## Developer setup

Run these commands from the Schedulr repository root in Windows PowerShell:

```powershell
py -m venv monitor_agent\.venv
.\monitor_agent\.venv\Scripts\python.exe -m pip install -r monitor_agent\requirements.txt
.\monitor_agent\.venv\Scripts\python.exe monitor_agent\gui_agent.py
```

The GUI uses the existing `agent.py` collector and `cloud_agent.py` pairing/publishing client. It now shows live CPU, memory, disk and network summaries, a top-process activity table, cloud sync status, and a color-coded activity log. The CLI remains available for developer diagnostics.

## Pair and monitor a Windows PC

1. Sign in to Schedulr on the web or Android app.
2. Open **System Monitor → Connect Windows PC**.
3. Enter a device name and generate a one-time pairing code. It expires after five minutes and can be used once.
4. Open **Schedulr Windows Agent** on the Windows PC.
5. Confirm that you own or are authorized to monitor the PC and consent to sending the selected telemetry.
6. Enter the one-time code and select **Pair this PC**.
7. Choose whether to enable **Task Monitor process sharing**. This is optional and separate from basic system telemetry.
8. Select **Start monitoring**. The agent displays cloud synchronization status and the last successful upload.

When Task Monitor process sharing is enabled, the agent sends accessible process names, PIDs, start times, CPU, RAM and I/O rates. It does not send paths, command lines or file contents. If it is disabled, the agent sends system-level metrics only.

Pairing a new PC replaces the currently paired PC for that Schedulr account (one device per account in this release). The device token is stored in Windows Credential Manager. The agent never asks for the user's Schedulr email or password.

Keep the agent running while live telemetry is needed. Selecting **Stop monitoring** stops uploads but does not remove the pairing credential. Close the agent to stop it as well.

## CLI developer commands

The existing CLI is retained for diagnostics:

```powershell
# Pair using the terminal-based developer flow
.\monitor_agent\.venv\Scripts\python.exe monitor_agent\cloud_agent.py pair

# Upload system telemetry only
.\monitor_agent\.venv\Scripts\python.exe monitor_agent\cloud_agent.py run

# Upload system telemetry and the process catalogue
.\monitor_agent\.venv\Scripts\python.exe monitor_agent\cloud_agent.py run --share-process-list

# Remove the local credential only; also disconnect/revoke the device in Schedulr
.\monitor_agent\.venv\Scripts\python.exe monitor_agent\cloud_agent.py forget
```

The upload interval can be set from 5 to 60 seconds using `--interval`. The default is five seconds.

## Build a standalone Windows EXE

The build script creates a windowed, one-file executable and copies the local public Supabase configuration beside it.

From the repository root:

```powershell
.\monitor_agent\build_windows.ps1
```

The script installs the build-only PyInstaller dependency and produces:

```text
monitor_agent\dist\SchedulrAgent.exe
monitor_agent\dist\supabase.config.json
```

The EXE does not require a separately installed Python runtime. The configuration file must remain beside the EXE. Do not distribute a configuration containing any secret or service-role key.

## Security notes

- Pairing codes are one-time and expire after five minutes.
- Device credentials are stored in Windows Credential Manager.
- Process-list sharing is opt-in.
- No process paths, command lines, file contents or passwords are collected.
- The agent is read-only and does not support remote commands.
