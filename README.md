# Schedulr

A Flutter technical simulator for single-CPU scheduling. Manage processes, choose a scheduling algorithm, and inspect a Gantt chart, waiting and turnaround times, completion times, and CPU utilization. It does not control real operating-system processes.

## Existing features

- Dashboard and process management (add, edit, delete, search and filter).
- Eight algorithms: FCFS, SJF, non-preemptive Priority, Round Robin, SRTF, Preemptive Priority, Multilevel Queue (MLQ), and Multilevel Feedback Queue (MLFQ).
- CPU busy/idle timeline and per-process metrics.
- Responsive navigation and light/dark themes.
- Side-by-side algorithm comparison: six metrics, metric charts, tied-best indicators, and individual Gantt charts.

Process data and theme selection are in memory. Process states are derived from the calculated schedule at a shared simulation clock. Phase 3 adds automatic playback, speed control, a dispatch-ordered ready queue, and a proportional interactive timeline; full-schedule metrics remain visible.

## Run locally

Use a Flutter SDK that includes Dart **3.13.5 or later within Dart 3.x**, as required by the existing `pubspec.yaml`. No SDK or dependency versions were changed in Phase 0. If dependency resolution fails, check `flutter --version` first.

```sh
flutter --version
flutter doctor
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run -d chrome
```

For Android, connect a device or start an emulator, then run `flutter run -d <device-id>` using the ID reported by `flutter devices`. Android builds need the locally configured Android SDK and Java 17-compatible tooling. Flutter regenerates machine-specific files as needed. No backend or database is required to launch the Flutter app in Phase 6. A standalone MySQL schema is now included for the upcoming full-stack integration.

## Structure

- `lib/main.dart` – app entry and theme state
- `lib/screens/app_shell.dart` – navigation, process list and latest result
- `lib/screens/` – dashboard, process manager, add form and simulator
- `lib/data/algorithm_comparison.dart` – independent comparison and derived response, throughput and context-switch metrics
- `lib/screens/comparison_screen.dart` – comparison dashboard
- `lib/data/scheduler.dart` – scheduling algorithms and metrics
- `lib/data/ready_queue.dart` – current ready-queue dispatch ordering
- `lib/widgets/interactive_gantt.dart` – live/full Gantt timeline and interval inspection
- `lib/data/simulation_snapshot.dart` – process states and remaining burst at a simulation timestamp
- `lib/models/process_model.dart` – process model and status enum
- `lib/data/mock_data.dart` – five sample processes
- `lib/theme/`, `lib/widgets/` – shared UI
- `test/` – scheduling unit tests and UI regression tests
- `docs/PHASE_0_AUDIT.md` – original audit
- `docs/PHASE_1.md` – scheduling conventions, limits, and verification checklist
- `docs/PHASE_2.md` – dynamic states, clock conventions and browser checks
- `docs/PHASE_3.md` – playback behavior, timeline design and verification checklist
- `docs/PHASE_4.md` – advanced algorithm policies and manual verification checklist
- `docs/PHASE_5.md` – comparison conventions, expected metrics and verification checklist

## Database (Phase 6)

See `database/README.md` for setup, `database/migrations/001_initial_schema.sql` for the schema, `database/tests/01_smoke_test.sql` for verification and `docs/PHASE_6.md` for the ERD and API contract. The Flutter app is not connected to the database yet.

## Development status

Phases 0–5: user confirmed working. Phase 6 adds the MySQL database foundation, setup instructions, ERD, and a transaction-based smoke test. The Flutter app and its tests are unchanged (111 expected tests). MySQL and Flutter are unavailable in the editing environment, so database import and regression checks require local verification. No dependency versions changed.

For simultaneous arrivals, input/list order breaks ties. SJF and Priority are non-preemptive; Round Robin places new arrivals at the slice boundary before requeuing the unfinished job. The timeline starts at zero and includes idle time. Context-switch cost is zero. Educational workload limits: up to 200 processes, arrival 0–10000, burst 1–2000, priority 1–10000, combined burst at most 2000 ms. See `docs/PHASE_1.md`.

## Phase 7: local backend
See [backend/README.md](backend/README.md) for Node.js setup, database configuration, API and Postman testing. Existing Flutter functionality remains unchanged.
