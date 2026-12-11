# Phase 1 — Core functionality and scheduling accuracy

## Baseline
Built from `Schedulr_Phase_0_Repair.zip`, the version for which the user reported both analyzer and test success. Existing UI, themes, four algorithms, and platform support are retained. No dependency upgrades.

## Changes
- Validate duplicate/empty/reserved process IDs, negative arrivals, nonpositive burst/priority, and invalid Round Robin quantum before scheduling. Invalid inputs raise `ArgumentError`; the simulator shows the message and clears stale results.
- Equal arrivals use original input (process-manager insertion) order. For SJF and Priority, ties use arrival then insertion order. This avoids lexicographic ordering such as P10 preceding P2.
- Round Robin uses a FIFO `Queue`; arrivals at slice end are admitted before the unfinished running job rejoins the queue. Adjacent runs of one process remain visually merged. Non-preemptive algorithms select only arrived jobs.
- Require actual completion data rather than fabricating fallback completion times. Return immutable result lists and preserve input order. Waiting = turnaround minus burst; turnaround = completion minus arrival; utilization = busy / elapsed time from zero. No context-switch cost or I/O blocking is modeled.
- Every add, edit (including name-only), or delete invalidates the prior result via a revision key. Dashboard results are also cleared.
- Add/edit forms validate individual limits. To keep synchronous scheduling and the existing eager Gantt rendering bounded, the simulator additionally checks aggregate limits: 200 jobs, 2000 ms combined burst, 10000 ms maximum arrival, 10000 maximum priority, 2000 maximum individual burst. These are application design choices, not operating-system limitations. The simulator reports an error if a saved workload exceeds the aggregate limits. Gantt blocks have a slightly wider minimum for larger timestamps.

## Verification
33 scheduler tests and one new widget regression test were authored. The two Phase 0 widget tests remain, for 36 test cases in total. Coverage includes all algorithms, exact timelines and metrics, idle time, ties, empty/single workloads, Round Robin quantum boundaries, invalid data, workload limits, conservation checks, immutable outputs, and name-only edit invalidation.

Expected reference workload (P1 arrival 0 burst 5 priority 2, P2 arrival 1 burst 3 priority 1, P3 arrival 2 burst 1 priority 3):

| Algorithm | Average waiting | Average turnaround | CPU utilization |
| --- | ---: | ---: | ---: |
| FCFS | 10/3 | 19/3 | 100% |
| SJF | 8/3 | 17/3 | 100% |
| Priority | 10/3 | 19/3 | 100% |
| Round Robin (q=2) | 10/3 | 19/3 | 100% |

Run in the new project folder:

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

Manually verify all four algorithms and edit a process name after running a simulation. Verify that the previous result is cleared. Try an invalid numeric input and an aggregate workload beyond the stated limits.

## Status and limitations
Static source review only for Phase 1; Flutter/Dart SDK is unavailable in the editing environment. No new tests or build have been executed here. The user must verify locally. Dynamic process states and playback remain Phase 2/3 tasks. Gantt segments remain merged and the timeline is not yet proportional at all durations; interactive visualization is deferred to Phase 3.
