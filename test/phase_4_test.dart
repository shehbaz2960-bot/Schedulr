import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/data/mock_data.dart';
import 'package:schedulr/data/ready_queue.dart';
import 'package:schedulr/data/scheduler.dart';
import 'package:schedulr/data/simulation_snapshot.dart';
import 'package:schedulr/main.dart';
import 'package:schedulr/models/process_model.dart';
import 'package:schedulr/screens/simulate_screen.dart';
import 'package:schedulr/theme/app_theme.dart';
import 'package:schedulr/widgets/interactive_gantt.dart';

import 'scheduler_test.dart' show process, timeline, expectMetrics;

void main() {
  test('SRTF preempts twice and calculates exact metrics', () {
    final input = [
      process('P1', 0, 7),
      process('P2', 2, 4),
      process('P3', 3, 1),
    ];
    final r = Scheduler.run(input, SchedulingAlgorithm.srtf);
    expect(timeline(r), ['P1:0-2', 'P2:2-3', 'P3:3-4', 'P2:4-7', 'P1:7-12']);
    expectMetrics(r, [12, 7, 4], [12, 5, 1], [5, 1, 0]);
  });

  test('SRTF retains earlier arrival on an equal remaining burst', () {
    final r = Scheduler.run([
      process('P1', 0, 4),
      process('P2', 2, 2),
    ], SchedulingAlgorithm.srtf);
    expect(timeline(r), ['P1:0-4', 'P2:4-6']);
  });

  test('Preemptive priority interrupts only for a higher priority', () {
    final r = Scheduler.run([
      process('P1', 0, 5, 3),
      process('P2', 1, 3, 1),
      process('P3', 2, 1, 1),
      process('P4', 3, 2, 4),
    ], SchedulingAlgorithm.preemptivePriority);
    expect(timeline(r), ['P1:0-1', 'P2:1-4', 'P3:4-5', 'P1:5-9', 'P4:9-11']);
    expectMetrics(r, [9, 4, 5, 11], [9, 3, 3, 8], [4, 0, 2, 6]);
  });

  test(
    'MLQ high queue uses RR and preempts low FCFS without reordering it',
    () {
      final input = [
        process('P1', 0, 6, 3),
        process('P2', 2, 3, 1),
        process('P3', 3, 2, 2),
        process('P4', 1, 1, 4),
      ];
      final r = Scheduler.run(
        input,
        SchedulingAlgorithm.multilevelQueue,
        quantum: 2,
      );
      expect(timeline(r), [
        'P1:0-2',
        'P2:2-4',
        'P3:4-6',
        'P2:6-7',
        'P1:7-11',
        'P4:11-12',
      ]);
      // Metrics are returned in arrival order: P1, P4, P2, P3.
      expectMetrics(r, [11, 12, 7, 6], [11, 11, 5, 3], [5, 10, 2, 1]);
      final snap = SimulationSnapshot.at(input, r, 4);
      expect(snap.runningId, 'P3');
      expect(readyQueue(snap, r, SchedulingAlgorithm.multilevelQueue), [
        'P2',
        'P1',
        'P4',
      ]);
    },
  );

  test(
    'MLQ admits boundary arrivals before rotating an unfinished high job',
    () {
      final r = Scheduler.run(
        [process('P1', 0, 4), process('P2', 2, 2)],
        SchedulingAlgorithm.multilevelQueue,
        quantum: 2,
      );
      expect(timeline(r), ['P1:0-2', 'P2:2-4', 'P1:4-6']);
    },
  );

  test('MLQ rejects a nonpositive quantum', () {
    expect(
      () => Scheduler.run([], SchedulingAlgorithm.multilevelQueue, quantum: 0),
      throwsArgumentError,
    );
  });

  test(
    'MLFQ demotes jobs and preserves unused Q1 quantum during preemption',
    () {
      final input = [
        process('P1', 0, 9),
        process('P2', 0, 3),
        process('P3', 7, 2),
      ];
      final r = Scheduler.run(
        input,
        SchedulingAlgorithm.multilevelFeedbackQueue,
      );
      expect(timeline(r), [
        'P1:0-2',
        'P2:2-4',
        'P1:4-7',
        'P3:7-9',
        'P1:9-10',
        'P2:10-11',
        'P1:11-14',
      ]);
      expectMetrics(r, [14, 11, 9], [14, 11, 2], [5, 8, 0]);
      expect(
        readyQueue(
          SimulationSnapshot.at(input, r, 7),
          r,
          SchedulingAlgorithm.multilevelFeedbackQueue,
        ),
        ['P1', 'P2'],
      );
      expect(
        readyQueue(
          SimulationSnapshot.at(input, r, 10),
          r,
          SchedulingAlgorithm.multilevelFeedbackQueue,
        ),
        ['P1'],
      );
    },
  );

  test('MLFQ bottom FCFS queue can be preempted by newly arrived jobs', () {
    final r = Scheduler.run([
      process('P1', 0, 9, 1),
      process('P2', 7, 1, 99),
    ], SchedulingAlgorithm.multilevelFeedbackQueue);
    expect(timeline(r), ['P1:0-7', 'P2:7-8', 'P1:8-10']);
  });

  test('MLFQ starts every process in Q0 regardless of input priority', () {
    final r = Scheduler.run([
      process('P1', 0, 1, 99),
      process('P2', 0, 1, 1),
    ], SchedulingAlgorithm.multilevelFeedbackQueue);
    expect(timeline(r), ['P1:0-1', 'P2:1-2']);
  });

  test('SRTF live queue uses remaining burst instead of original burst', () {
    final input = [
      process('P1', 0, 10),
      process('P2', 7, 4),
      process('P3', 8, 1),
    ];
    final r = Scheduler.run(input, SchedulingAlgorithm.srtf);
    final snap = SimulationSnapshot.at(input, r, 8);
    expect(snap.runningId, 'P3');
    expect(readyQueue(snap, r, SchedulingAlgorithm.srtf), ['P1', 'P2']);
  });

  for (final algorithm in [
    SchedulingAlgorithm.multilevelQueue,
    SchedulingAlgorithm.multilevelFeedbackQueue,
  ]) {
    test(
      '${algorithm.name}: trace includes exactly the ready processes at every tick',
      () {
        final input = [
          process('P1', 2, 9, 4),
          process('P2', 5, 3, 1),
          process('P3', 5, 7, 2),
          process('P4', 30, 2, 5),
        ];
        final r = Scheduler.run(input, algorithm);
        for (var t = 0; t <= r.totalTime; t++) {
          final snap = SimulationSnapshot.at(input, r, t);
          final actual = readyQueue(snap, r, algorithm);
          expect(
            actual,
            unorderedEquals(
              snap.processes
                  .where((p) => p.status == ProcessStatus.ready)
                  .map((p) => p.id),
            ),
          );
        }
        expect(() => r.readyQueueByTime.clear(), throwsUnsupportedError);
        expect(() => r.readyQueueByTime[2]!.add('bad'), throwsUnsupportedError);
      },
    );
  }

  testWidgets(
    'One millisecond active Gantt segment fits at normal and enlarged text sizes',
    (tester) async {
      final result = Scheduler.run(
        MockData.processes,
        SchedulingAlgorithm.srtf,
      );
      expect(result.segments.first.start, 0);
      expect(result.segments.first.end, 1);
      for (final scale in [1.0, 1.5, 2.0]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: InteractiveGantt(
                    result: result,
                    time: 0,
                    onInspect: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final first = find.byKey(const ValueKey('gantt-segment-0'));
        expect(tester.getSize(first).width, 52);
        expect(
          find.descendant(of: first, matching: find.text('Active')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: 'Text scale $scale');
      }
    },
  );

  testWidgets(
    'All advanced algorithms can be selected and run in the simulator',
    (tester) async {
      tester.view.physicalSize = const Size(1500, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const ProcessManagerApp());
      await tester.tap(find.text('Simulation'));
      await tester.pumpAndSettle();
      const options = {
        SchedulingAlgorithm.srtf: 'SRTF · Shortest Remaining Time',
        SchedulingAlgorithm.preemptivePriority: 'Preemptive Priority',
        SchedulingAlgorithm.multilevelQueue: 'MLQ · Multilevel Queue',
        SchedulingAlgorithm.multilevelFeedbackQueue:
            'MLFQ · Multilevel Feedback Queue',
      };
      for (final entry in options.entries) {
        final dropdown = find.byType(
          DropdownButtonFormField<SchedulingAlgorithm>,
        );
        await tester.ensureVisible(dropdown);
        await tester.tap(dropdown);
        await tester.pumpAndSettle();
        final option = find.text(entry.value).last;
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
        final run = find.text('Run Simulation');
        await tester.ensureVisible(run);
        await tester.tap(run);
        await tester.pumpAndSettle();
        final screen = tester.widget<SimulateScreen>(
          find.byType(SimulateScreen),
        );
        final expected = Scheduler.run(MockData.processes, entry.key);
        expect(timeline(screen.result!), timeline(expected));
        expect(screen.snapshot.time, 0);
        expect(
          tester.takeException(),
          isNull,
          reason: 'Layout for ${entry.key.name}',
        );
      }
    },
  );
}
