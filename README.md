# Schedulr

**CPU scheduling simulation and live Windows system monitoring**

Schedulr is an Operating Systems semester project built with Flutter, Supabase and Python. It combines an interactive CPU scheduling simulator with read-only Windows system monitoring, accessible through a web application and an Android app.

[Live Web Application](https://schedulr-theta-rose.vercel.app) · [GitHub Releases](https://github.com/shehbaz2960-bot/Schedulr/releases)

## Features

### CPU scheduling simulator

- Create and manage processes with configurable scheduling parameters.
- Explore execution through interactive Gantt charts and playback.
- Analyze waiting, turnaround, response and completion times, CPU utilization and throughput.
- Compare algorithms, save workloads and review simulation history.

| Algorithm | Scheduling policy |
| --- | --- |
| FCFS | First Come, First Served |
| SJF | Shortest Job First (non-preemptive) |
| SRTF | Shortest Remaining Time First |
| RR | Round Robin |
| Priority | Non-preemptive priority scheduling |
| Preemptive Priority | Priority scheduling with preemption |
| MLQ | Multilevel Queue |
| MLFQ | Multilevel Feedback Queue |

### Live Windows monitoring

- Observe CPU, RAM, disk, network and per-core CPU activity.
- View recent telemetry graphs and top processes.
- Track individual processes, application groups and upcoming applications.
- Import process or application identities into the simulator and assign hypothetical scheduling parameters.
- Access telemetry remotely from web and Android.

### Cloud and accounts

- Authentication, email verification, OTP login and password recovery.
- Cloud synchronization, saved workloads and simulation history.
- Short-lived, single-use device pairing codes.
- User-isolated database access through Row Level Security (RLS).
- Dark and light themes.

## Architecture

```mermaid
flowchart LR
    W[Flutter Web - Vercel] <--> S[Supabase Auth and API]
    A[Flutter Android] <--> S
    S <--> D[(PostgreSQL)]
    P[Windows Agent - Python] -->|Authorized telemetry| S
    O[Windows processes and resources] -->|Read-only measurements| P
```

Flutter clients perform scheduling simulations. The Windows agent collects actual resource measurements and sends selected telemetry to Supabase using a paired device credential. The clients access authorized data through the shared cloud backend.

## Getting started

### Web

Open the [live application](https://schedulr-theta-rose.vercel.app), sign in or create an account, and begin creating scheduling workloads.

### Android

Download the APK from [GitHub Releases](https://github.com/shehbaz2960-bot/Schedulr/releases) once the release assets are published. Install it from the trusted download source and sign in. Use the same account on web and Android to access your shared workspace.

### Windows Agent

1. Download `SchedulrAgent-Setup.exe` from GitHub Releases once published.
2. Install and open the Windows Agent.
3. Sign in to Schedulr on web or Android and open the monitoring device connection screen.
4. Generate a one-time pairing code and enter it into the Windows Agent.
5. Confirm authorization and consent, then pair the computer.
6. Optionally enable process details sharing for Task Monitor.
7. Select **Start monitoring** and view the telemetry in Schedulr.

Keep the agent running and connected to the internet for live monitoring. Your phone and PC do not need to share the same Wi-Fi network. Stop monitoring whenever you want to discontinue telemetry collection.

The APK and installer are intended for direct distribution and academic testing, not app-store or code-signed production distribution.

## Technology stack

| Layer | Technology |
| --- | --- |
| Application | Flutter, Dart |
| Cloud backend | Supabase Auth and API |
| Database | PostgreSQL |
| Database access control | Row Level Security |
| System monitoring | Python, psutil |
| Windows agent GUI | Tkinter |
| Executable and installer | PyInstaller, Inno Setup |
| Web hosting | Vercel |
| Version control | Git, GitHub |

## Repository structure

```text
lib/                   Flutter application source
  cloud/               Cloud integration and workspace services
  data/                Scheduling engine and simulation data
  models/              Application data models
  screens/             User interface screens
  theme/               Visual styling
  widgets/             Reusable components
monitor_agent/         Windows agent, build scripts and tests
  installer/           Installer preparation and Inno Setup source
supabase/
  migrations/          Database migrations
  tests/               Database and access-control tests
test/                  Flutter automated tests
docs/                  Development documentation
android/               Android platform project
web/                   Web platform project
```

## Developer setup

Install Flutter and Git. Android builds require the Android SDK and accepted licenses. Agent development requires Python on Windows; installer compilation requires Inno Setup.

```powershell
git clone https://github.com/shehbaz2960-bot/Schedulr.git
cd Schedulr
flutter pub get
```

### Supabase configuration

For a separate backend, review and apply the SQL files in `supabase/migrations/` in numerical order to a new Supabase project. Configure email authentication, OTP templates, email delivery and authentication redirect URLs. Do not replay the initial schema over an already configured production project.

Create the local configuration file:

```powershell
Copy-Item supabase.config.example.json supabase.config.json
```

Set the project URL and client publishable key in the configuration:

```json
{
  "SUPABASE_URL": "https://YOUR-PROJECT.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_YOUR_KEY"
}
```

Never put a service-role key, secret API key, SMTP password or device credential in a Flutter client or commit local credentials to Git.

### Run locally

```powershell
flutter run -d chrome --dart-define-from-file=supabase.config.json
```

### Build web and Android

```powershell
flutter build web --release --dart-define-from-file=supabase.config.json
flutter build apk --release --dart-define-from-file=supabase.config.json
```

Web output: `build/web/`

Android output: `build/app/outputs/flutter-apk/app-release.apk`

### Run the Windows Agent from source

From the repository root on Windows:

```powershell
py -m venv monitor_agent\.venv
.\monitor_agent\.venv\Scripts\python.exe -m pip install -r .\monitor_agent\requirements.txt
.\monitor_agent\.venv\Scripts\python.exe .\monitor_agent\gui_agent.py
```

For executable and installer packaging, refer to `monitor_agent/README.md` and `monitor_agent/installer/BUILD-README.txt`.

### Testing

```powershell
flutter analyze
flutter test
```

Python agent tests are located in `monitor_agent/`. SQL checks in `supabase/tests/` cover the schema, workspace isolation, monitoring security, workload storage, application and task monitoring, and device pairing. Review these scripts before running them in a suitable test environment.

## Security, privacy and limitations

- Monitoring requires authorization and is read-only. The agent does not remotely execute commands, terminate processes or control Windows scheduling.
- Process sharing is optional. Share process information only on computers you are authorized to monitor.
- Device credentials are stored using Windows credential storage. Pairing codes expire and are intended for single use.
- Scheduling results are simulations. Importing a live application does not recreate Windows scheduling decisions or predict its future CPU burst.
- System-wide network measurements do not represent exact individual download completion percentages. Process readings are subject to operating-system access restrictions and sampling limitations.
- Live remote telemetry requires an active, connected Windows Agent.

## Project purpose

Schedulr demonstrates operating-system scheduling concepts, performance analysis, real resource observation, secure cloud integration and cross-platform development in one academic project.
