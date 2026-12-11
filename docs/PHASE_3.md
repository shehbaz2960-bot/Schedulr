# Phase 3 — Interactive simulation and Gantt chart

## Verified baseline

The user confirmed the final Phase 2 Sequential version works properly, including compact process labels after deletion. This phase preserves the exact scheduler, process model, simulation snapshot, process-numbering logic, and all prior tests. It does not change dependency versions or add external packages.

## Implemented behavior

- Run Simulation computes the entire schedule and initializes the clock at zero, paused. Play starts replay of the calculated schedule; Pause stops it; Resume continues from the shared clock. Replay restarts at zero after completion.
- Default 1× speed advances one simulated millisecond per 500 real milliseconds. 0.5×, 2× and 4× are also available. The timer stops at the exact final simulation time, when the simulation page is left, on result changes, and on disposal.
- Reset, Previous ms, Next ms, Finish, and slider seeking stop playback before changing the clock. Opening Gantt interval details also pauses playback. Changing an algorithm or Round Robin quantum recalculates and resets a paused result.
- The ready queue excludes the currently running process. For FCFS it follows arrival/input order; SJF and Priority sort currently ready jobs according to scheduler rules (future arrivals may change selection); Round Robin uses the next dispatch of currently ready jobs from the immutable computed schedule.
- The live Gantt shows completed intervals and the active interval, with proportional elapsed fill. Full schedule view reveals future intervals as unfilled outlines. The width is exactly 52 logical pixels per simulated millisecond, with no artificial minimum or maximum segment width. Start/end markers, active borders, distinct process colors, gray idle blocks, elapsed busy/idle totals, and selectable interval details are provided. Horizontal scrolling is manual; no automatic follow or zoom in this revision.
- Full-schedule aggregate and per-process metrics remain visible and explicitly labeled; live values are shown in the clock and timeline. Adjacent Round Robin slices of the same process remain merged, consistent with the unchanged scheduler. No I/O or context-switch overhead is simulated. Playback is a visualization, not actual CPU execution.

## Local verification

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

Expected total: 56 tests (49 baseline + 7 new). Not executed in the editing environment because Flutter/Dart are unavailable.

### Browser checks

1. Default processes, FCFS: run and verify time 0, P1 running, and live timeline containing only P1's active interval. At 1× speed each simulated ms takes about 0.5 seconds.
2. Pause after several ticks; wait and verify clock unchanged. Resume and switch to 4×, then reset while playing. Verify clock returns to zero and stays there. Previous/Next and slider should pause and move to selected time.
3. At 8 ms P1 is completed and P2 is running; at 13 ms P3 runs; at 26 ms all are completed and the timer stops. Replay starts at zero. Full schedule metrics should match Phase 1 at all clock positions.
4. Observe Gantt fill, proportional duration, active border, start/end markers; switch between Live timeline and Full schedule. Click a block to inspect timing and verify playback pauses. Horizontally scroll for later blocks.
5. Round Robin, quantum 2: at time 2 P2 runs and ready queue is P3 → P1; at time 4 P3 runs and ready queue is P1 → P4 → P5 → P2. Verify playback stops and clock resets on algorithm/quantum changes.
6. Leave Simulation while playing: Dashboard and Processes retain the paused snapshot. Return and resume. Edit/delete a process and verify old result clears and sequential numbering remains correct.
7. Test a process arriving at 3 ms with burst 2: IDLE 0–3, P1 3–5, busy 2 ms, idle 3 ms, utilization 40%. Inspect idle block and ensure no process is Running before arrival.
8. Test light/dark theme and narrow browser size. Look for overflow, scrolling problems or console errors.

## Scope

The existing four algorithms are unchanged. Advanced algorithms belong to Phase 4. Authentication, OTP verification, database, API deployment, saved scenarios and APK testing remain later phases. No commercial server management or teaching/quiz modules are planned.
