# Phase 5 — Algorithm comparison and performance analytics

Base: user-confirmed working Phase 4 Responsive Fix. Adds a separate Compare destination for all eight algorithms. The original scheduling engine, original simulator, playback, dynamic process states, Gantt widget, input limits, and 99 existing tests are unchanged. No dependencies added.

## Comparison workflow

1. Create a workload in Processes, then open Compare.
2. Choose a shared RR/MLQ quantum (1–6 ms); MLFQ retains its fixed 2/4/FCFS policy.
3. Run Compare all algorithms. Every algorithm receives the identical immutable input list; this does not modify the simulation clock or result.
4. Review the horizontally scrollable table, choose one of six metrics for the bar chart, and select an algorithm under Schedule details for its completed Gantt chart and per-process metrics.
5. Changes to processes or the comparison quantum invalidate the comparison. Process changes also reset the comparison's UI to default settings. No comparison is saved across app restarts yet.

## Metric definitions

- Waiting: turnaround minus burst.
- Turnaround: completion minus arrival.
- Response: first CPU execution start minus arrival, not total waiting.
- CPU utilization: busy time divided by elapsed time from zero, expressed as a percentage.
- Throughput: completed processes / total simulated ms, including idle time.
- Context switches: direct transitions between distinct running process IDs; initial dispatch, idle transitions, and consecutive slices of the same process are excluded. This counts process-to-process handoffs, not all kernel dispatches or switch overhead.

Lower waiting, turnaround, response and context switches are highlighted; higher CPU utilization and throughput are highlighted. All ties are included, using a tolerance of 1e-9. There is no aggregate ranking. Under this CPU-only, zero-switch-cost, work-conserving model, utilization and throughput are identical across policies for a given valid workload. A shorter wait is not automatically better for fairness or priority-sensitive workloads.

## Manual acceptance values

Default five processes; RR and MLQ quantum 2 ms; all algorithms total time 26 ms, CPU utilization 100%, throughput 5/26 = 0.1923 jobs/ms.

| Algorithm | Avg waiting | Avg turnaround | Avg response | Context switches |
|---|---:|---:|---:|---:|
| FCFS | 9.80 | 15.00 | 9.80 | 4 |
| SJF | 8.80 | 14.00 | 8.80 | 4 |
| Priority | 10.40 | 15.60 | 10.40 | 4 |
| Round Robin | 14.40 | 19.60 | 2.80 | 13 |
| SRTF | 7.20 | 12.40 | 3.00 | 6 |
| Preemptive Priority | 10.40 | 15.60 | 10.40 | 4 |
| MLQ | 12.60 | 17.80 | 7.80 | 11 |
| MLFQ | 14.20 | 19.40 | 2.00 | 10 |

Times are simulated ms. Values independently checked using a Python reference calculation. SRTF wins waiting/turnaround; MLFQ wins response; FCFS/SJF/Priority/Preemptive Priority tie for fewest direct switches. All tie for utilization and throughput.

Additional edge case: P1 arrives 3, burst 2; P2 arrives 8, burst 2. All algorithms: 10 ms total, 40% utilization, throughput 0.2000 jobs/ms, zero waiting/response/direct switches, turnaround 2 ms. Empty workload disables Compare.

## Verification

Run `flutter pub get`, `flutter analyze`, `flutter test`, `flutter run -d chrome`. Expected 111 tests (99 previous + 12 new). New tests cover identical input, reference values, response time, context switch definitions, ties, empty/invalid inputs, mobile layout, isolated comparison state, invalidation on process edit/deletion and quantum change. Test files from Phase 4 are unchanged. The Flutter SDK is not available in the editing environment; analyzer, tests and browser behavior require local verification.

Manual checks: compare defaults; change chart metric; inspect all eight Gantt charts; change quantum and rerun; navigate to/from Simulation and confirm clock/result preserved; edit/add/delete and ensure stale comparisons disappear; resize window and check both themes. Phase 6 will introduce database design. No account, backend or persistence is added in Phase 5.
