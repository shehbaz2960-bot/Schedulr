# Phase 0 — Preparation and source audit

## Scope and evidence

Reviewed the active Flutter source (14 Dart files), the existing startup test, dependency and platform configuration, and archive structure. The original ZIP is the backup and was not edited. The clean baseline preserves every file under `lib/` and `test/` byte-for-byte. All relative imports in active Dart source were checked for existing target files. No Dart or Flutter SDK was available in the audit environment; no analyzer, Flutter test, or build was executed. The findings below are static review findings, not runtime test results.

## Cleanup

Removed generated build outputs, `.dart_tool` (including a browser profile and cache), `.idea`, `.iml` files, Android `.gradle`, platform ephemeral files, and machine-specific generated configuration. Removed `lib_old/`, `New ZIP.zip` and the nested `pubspec/` backup folder from the active project; these remain in the original archive. No active imports referenced these folders. The existing platform source and root `pubspec.yaml` / `pubspec.lock` are retained. Android Gradle wrapper scripts and JAR are kept and tracked for the baseline; these binaries/scripts came from the original archive, not a fresh trusted download. `.gitignore` now excludes the legacy backup paths. Added project README and this audit. No application feature changes or dependency upgrades were made.

## Architecture and findings

| Area | Finding | Action |
| --- | --- | --- |
| `scheduler.dart` | FCFS sorts by arrival then string ID; SJF selects shortest available burst; priority selects lowest available numeric priority; RR uses FIFO with arrivals at the quantum boundary inserted before requeuing the running process. | Phase 1: assert exact expected schedules and decide/document tie rules. |
| `scheduler.dart` | Idle segments already exist, including initial idle time. Completion, turnaround and waiting are computed; utilization is busy time / elapsed time from zero. | Phase 1: test initial/intermediate idle and metrics, do not reimplement blindly. |
| `scheduler.dart` | Engine does not reject duplicate IDs, the reserved `IDLE` ID, negative arrivals, or nonpositive bursts/priorities. Duplicate IDs can break completion tracking (non-preemptive empty `reduce`, RR incomplete results). Nonpositive quantum is silently clamped to 1. | Phase 1: explicit validation, clear errors and tests. |
| `scheduler.dart` | Completion fallback (`arrival + burst`) can conceal incomplete scheduling; adjacent same-process slices are merged. | Phase 1: require real completion. Preserve event boundaries separately when live simulation needs them. |
| `scheduler.dart` | Lexicographic IDs sort `P10` before `P2` on otherwise identical ties. RR uses a list with `removeAt(0)`; very large burst times may produce many iterations. | Phase 1: define deterministic tie policy and bounded/safe inputs; consider queue efficiency. |
| Add/edit forms | Existing validators reject invalid integers, negative arrivals and nonpositive burst/priority. No practical upper bounds are enforced. | Phase 1: align form and engine validation; test error paths. |
| `app_shell.dart` | Owns process list and last result. Add/edit/delete clear dashboard result. Simulation key includes timing, priority and status but not process name; a name-only edit can leave old metrics on simulator because the list is mutated in place. | Phase 1: consistent invalidation and regression test. |
| `mock_data.dart`, `process_model.dart`, dashboard | Static running/ready/waiting/completed labels; simulation does not update them. Initial sample contains waiting states without I/O simulation. | Phase 2: derive lifecycle from simulated time; blocked/Waiting only if modeled. |
| `simulate_screen.dart` | Existing Gantt chart already distinguishes idle, shows timing and uses color. Results are computed all at once. | Phase 3: add playback/step controls and interactive timeline, preserving existing view. |
| `test/widget_test.dart` | Only checks MaterialApp exists; no algorithm or edge-case tests. | Phase 1: scheduler unit tests and relevant UI regression tests. |
| Persistence | In-memory state only. | Phase 6: persistent scenarios/history. |

## Phase 1 acceptance cases (expected values; not executed)

Common workload: P1(arrival 0, burst 5, priority 2), P2(1, 3, 1), P3(2, 1, 3). Assume zero context-switch cost, time measured from 0, and quantum 2 for RR.

| Algorithm | Expected timeline | Completion P1/P2/P3 | Waiting P1/P2/P3 | Average waiting | Average turnaround |
| --- | --- | --- | --- | --- | --- |
| FCFS | P1 0–5; P2 5–8; P3 8–9 | 5/8/9 | 0/4/6 | 10/3 | 19/3 |
| SJF | P1 0–5; P3 5–6; P2 6–9 | 5/9/6 | 0/5/3 | 8/3 | 17/3 |
| Priority | P1 0–5; P2 5–8; P3 8–9 | 5/8/9 | 0/4/6 | 10/3 | 19/3 |
| RR (q=2) | P1 0–2; P2 2–4; P3 4–5; P1 5–7; P2 7–8; P1 8–9 | 9/8/5 | 4/4/2 | 10/3 | 19/3 |

All four should have busy=9, idle=0, total=9, utilization=100% for this workload. Additional idle case: P1(3,2), P2(7,1) gives IDLE 0–3, P1 3–5, IDLE 5–7, P2 7–8; utilization 37.5%, waiting 0 for both. Add tests for empty input, one process, ties, invalid inputs, and RR quantum boundaries. These expectations are hand-derived; automated tests belong to Phase 1.

## Runtime verification gate

Run `flutter pub get`, `flutter analyze`, `flutter test` and `flutter run -d chrome` (or another available device). Verify navigation, light/dark mode, adding/editing/deleting, all four algorithms and idle display. Record any failures before Phase 1. Do not treat this audit as proof of successful compilation.
