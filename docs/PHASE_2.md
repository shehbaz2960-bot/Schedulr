# Phase 2 — Dynamic process management

Based on Phase 1 (user reported analyzer and automated tests passing; manual Chrome testing was not confirmed). The original scheduling engine is unchanged. All changes are separate from the previous ZIP.

## Implemented
- A derived, immutable simulation snapshot uses the scheduler's Gantt segments and input process attributes. Mock status assignments no longer drive the interface.
- Manual simulation clock: run, reset clock, previous/next millisecond, slider and finish. Running a schedule starts the clock at zero, not at completion. All three screens share the same snapshot.
- Before a schedule exists, arrival-zero processes are ready and future arrivals are not arrived. During a schedule, the interval convention is start-inclusive and end-exclusive. At a boundary the previous process has consumed the elapsed burst, and the next eligible scheduled process is running. Completed processes show their actual completion times. Remaining burst is zero after completion.
- Dashboard shows current simulation time, counts and current CPU process. Process manager supports state filters and displays remaining burst and completion time. Add/edit/delete clear the previous schedule and reset the clock; changing the algorithm or RR quantum recomputes the schedule and resets the clock.
- Responsive navigation now keeps the workspace mounted across desktop/mobile layout changes.
- Ready IDs in the clock panel are listed in input order, not actual scheduler queue order. `Waiting` (I/O blocked) remains a model enum but is not generated, because this CPU-only model does not implement I/O.
- The Gantt chart and aggregate metrics continue to display the full calculated schedule; automatic playback, progressive/interactive Gantt and speed controls are Phase 3.

## Chrome acceptance checks
1. Before running, default P1 is ready and P2–P5 are not arrived. No process is running.
2. Run FCFS. Clock 0: P1 running, remaining burst 8. At clock 4: P1 running, remaining 4; P2–P5 ready. At clock 8: P1 completed at 8, P2 running with remaining 5. At 26: all completed; CPU finished. Navigate between dashboard, processes and simulation to check consistency.
3. Run RR with quantum 2. At 2: P2 running, P1 ready with 6 remaining, P3 ready, P4/P5 not arrived. At 6: P1 running with 6 remaining. Move clock back to 0 and confirm restored state.
4. Create two jobs (arrival 3/burst 2 and arrival 8/burst 2). Run FCFS and inspect idle at 0 and 6, first completion at 5 and final completion at 10.
5. Run any schedule, move the clock, then edit a process name or add/delete a process. Verify previous results clear and clock returns to zero. Try search and each state filter, mobile-width resizing and light/dark modes.
6. Verify previous Phase 1 functionality and default full schedule metrics: FCFS 9.80 / 15.00; SJF 8.80 / 14.00; Priority 10.40 / 15.60; RR(q=2) 14.40 / 19.60 (average waiting / turnaround in ms); all 100% utilization and 26 ms total.

## Tests and verification
Nine new snapshot unit tests and one cross-screen widget test were added (46 total including Phase 1). Flutter/Dart unavailable in the editing environment; new tests have not been run. Run `flutter pub get`, `flutter analyze`, `flutter test` and `flutter run -d chrome` locally. Authentication, backend, database and APK distribution remain later phases.

## Phase 2 follow-up — Process ID reuse
The user reported that Phase 1/2 checks passed, except that deleted process numbers were never reused. The app now allocates the smallest positive unused `P` number from the current process list. Deleting P2 and P4 allows the next additions to use P2, P4, then P6 (assuming P1, P3 and P5 remain). Clearing the entire list restarts numbering at P1. Existing processes keep their IDs, and new processes are still appended in insertion order so scheduling tie-breaks remain unchanged. Add/edit/delete still invalidate previous results. Two widget regression tests cover gap reuse and restarting from an empty list (48 tests total expected); Flutter is unavailable in the editing environment, so run the tests locally.

## Phase 2 follow-up — Continuous process numbering
The user confirmed the previous ID-reuse fix worked and requested immediate renumbering after deletion. This supersedes the gap-reuse policy above. IDs are now scenario-local labels P1 through Pn, following insertion order. Deleting any process compacts the IDs of surviving processes immediately; adding a new process appends P(n+1). All other input attributes and relative order are preserved. Prior simulations are invalidated as before. Tests now cover deleting the first process, deleting middle processes, appending and clearing the list (49 expected total). Flutter/Dart are unavailable in the editing environment; local verification is required. When adding cloud persistence, use immutable database keys separate from these mutable display labels.
