# Schedulr

A Flutter educational simulator for single-CPU scheduling. Manage processes, choose a scheduling algorithm, and inspect a Gantt chart, waiting and turnaround times, completion times, and CPU utilization. It does not control real operating-system processes.

## Existing features

- Dashboard and process management (add, edit, delete, search and filter).
- FCFS, non-preemptive SJF, non-preemptive priority (lower number is higher priority), and Round Robin (quantum 1–6 ms in the UI).
- CPU busy/idle timeline and per-process metrics.
- Responsive navigation and light/dark themes.

Process data and theme selection are in memory. Process statuses are currently sample/static values, not a live simulation. The scheduling engine computes the full result rather than animating execution.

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

For Android, connect a device or start an emulator, then run `flutter run -d <device-id>` using the ID reported by `flutter devices`. Android builds need the locally configured Android SDK and Java 17-compatible tooling. Flutter regenerates machine-specific files as needed. No backend or database is required.

## Structure

- `lib/main.dart` – app entry and theme state
- `lib/screens/app_shell.dart` – navigation, process list and latest result
- `lib/screens/` – dashboard, process manager, add form and simulator
- `lib/data/scheduler.dart` – scheduling algorithms and metrics
- `lib/models/process_model.dart` – process model and status enum
- `lib/data/mock_data.dart` – five sample processes
- `lib/theme/`, `lib/widgets/` – shared UI
- `test/` – existing startup smoke test
- `docs/PHASE_0_AUDIT.md` – audit and Phase 1 acceptance cases

## Development status

Phase 0: archive cleanup and static source audit. Runtime baseline verification is pending on a Flutter-equipped machine. All active Dart source and the existing test are unchanged. Keep the original uploaded ZIP as a backup.
