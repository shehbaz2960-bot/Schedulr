# Phase 4 — Advanced scheduling algorithms

Base: the user-verified Phase 3 Responsive Fix. Original process management, four scheduling algorithms, interactive timeline, simulation clock and navigation remain in place. All previous tests are retained; existing parameterized tests now also exercise the four new enum values.

## Policies

- **SRTF:** At each integer CPU tick, choose the arrived unfinished process with the smallest remaining burst. Ties use earliest arrival, then input order.
- **Preemptive priority:** At each tick, choose the lowest numerical priority. Ties use earliest arrival, then input order.
- **MLQ:** Fixed queues. Priorities 1–2 are high (Round Robin, adjustable 1–6 ms in the UI), priorities 3 and higher are low (FCFS). Strict queue priority means a high arrival immediately interrupts a low job, which resumes at the head of its queue. Boundary arrivals join before RR rotation.
- **MLFQ:** Every new process enters Q0 regardless of its input priority. Q0 uses 2 ms RR, Q1 uses 4 ms RR, Q2 uses FCFS. Jobs using their entire quantum without finishing are demoted. Higher queues interrupt lower queues; interrupted jobs keep their place and remaining time allowance. There is no aging, periodic priority boost, or I/O blocking in this chosen policy. These are specific illustrative configurations, not universal definitions of MLQ or MLFQ.

All algorithms use zero context-switch overhead, integer simulated milliseconds and the existing limits. Gantt intervals remain compact, merging adjacent execution of the same process even across quantum boundaries. The ready queue for MLQ and MLFQ uses a recorded per-tick dispatch order, rather than inferring it from future intervals. The UI displays the combined ordered ready queue rather than separate queue lanes. MLFQ quantums are fixed in this phase; the shared quantum slider applies to RR and MLQ only. Algorithm changes still pause and recompute an existing simulation at time zero.

## Run

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

There are 99 expected tests (57 original, 28 additional cases through parameterized tests, 14 Phase 4 tests). The Flutter SDK is unavailable in the editing environment; these counts are from source inspection, not a successful test run.

## Manual verification

Use the default workload (P1: 0/8/1, P2: 1/5/2, P3: 2/3/3, P4: 3/6/2, P5: 4/4/4; fields arrival/burst/priority). Select each new algorithm, run it and choose Full schedule. All four should finish at 26 ms with 100% CPU utilization. Check that each new algorithm supports play/pause, timeline inspection and clock stepping. Changing the algorithm during playback must reset the clock and stop playback. Changing MLQ quantum also resets the run. Resize the browser and verify all eight options remain accessible.

Dedicated tests cover exact timelines and metrics, preemption, ties, boundary arrivals, demotion, retained quantum, trace consistency, and dropdown integration. Phase 5 will compare the algorithms using identical input; database and authentication are intentionally outside this phase.

## Phase 4 layout repair

A local test run reported 97 passing tests and one 8 px bottom RenderFlex overflow in the advanced-algorithm integration test. Static inspection identifies a likely source: SRTF's first interval is 1 ms (52 px), and the unbounded Active label can wrap in the fixed-height Gantt item. The timeline now reserves 124 px and bounds both label rows to 20 px, scaling text down rather than wrapping. Proportional segment widths and scheduling logic are unchanged. A regression test covers the 1 ms SRTF segment at normal and enlarged text sizes. The existing integration test still checks all four new algorithms, with a per-algorithm failure message. The Flutter SDK is unavailable here, so the repair requires local verification.
