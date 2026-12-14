import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/data/algorithm_comparison.dart';
import 'package:schedulr/data/mock_data.dart';
import 'package:schedulr/data/scheduler.dart';
import 'package:schedulr/main.dart';
import 'package:schedulr/screens/comparison_screen.dart';
import 'package:schedulr/screens/processes_screen.dart';
import 'package:schedulr/screens/simulate_screen.dart';
import 'package:schedulr/widgets/gradient_button.dart';
import 'package:schedulr/widgets/interactive_gantt.dart';

import 'scheduler_test.dart' show process, timeline;

void main() {
  test(
    'Comparison runs every algorithm on identical input with shared quantum',
    () {
      final input = MockData.processes;
      final c = AlgorithmComparison.run(input, quantum: 3);
      expect(c.processCount, 5);
      expect(c.quantum, 3);
      expect(
        c.performances.map((p) => p.algorithm),
        SchedulingAlgorithm.values,
      );
      for (final p in c.performances) {
        final expected = Scheduler.run(input, p.algorithm, quantum: 3);
        expect(timeline(p.result), timeline(expected));
        expect(p.result.averageWaiting, expected.averageWaiting);
        expect(p.result.totalTime, 26);
        expect(p.result.cpuUtilization, 100);
        expect(p.throughput, closeTo(5 / 26, 1e-10));
      }
      expect(() => c.performances.clear(), throwsUnsupportedError);
    },
  );

  test(
    'Default workload comparison matches independently calculated metrics',
    () {
      final c = AlgorithmComparison.run(MockData.processes);
      expect(c.performances.map((p) => p.result.averageWaiting), [
        9.8,
        8.8,
        10.4,
        14.4,
        7.2,
        10.4,
        12.6,
        14.2,
      ]);
      expect(c.performances.map((p) => p.averageResponse), [
        9.8,
        8.8,
        10.4,
        2.8,
        3.0,
        10.4,
        7.8,
        2.0,
      ]);
      expect(c.performances.map((p) => p.contextSwitches), [
        4,
        4,
        4,
        13,
        6,
        4,
        11,
        10,
      ]);
      expect(
        c.bestFor(ComparisonMetric.waiting).single.algorithm,
        SchedulingAlgorithm.srtf,
      );
      expect(
        c.bestFor(ComparisonMetric.response).single.algorithm,
        SchedulingAlgorithm.multilevelFeedbackQueue,
      );
    },
  );

  test('FCFS response equals waiting and counts four direct switches', () {
    final c = AlgorithmComparison.run(MockData.processes);
    final p = c.performances.first;
    expect(p.responseTimes, {'P1': 0, 'P2': 7, 'P3': 11, 'P4': 13, 'P5': 18});
    expect(p.averageResponse, 9.8);
    expect(p.contextSwitches, 4);
    expect(() => p.responseTimes.clear(), throwsUnsupportedError);
  });

  test('Preemption measures first response rather than total waiting', () {
    final input = [
      process('P1', 0, 7),
      process('P2', 2, 4),
      process('P3', 3, 1),
    ];
    final c = AlgorithmComparison.run(input);
    final p = c.performances.firstWhere(
      (p) => p.algorithm == SchedulingAlgorithm.srtf,
    );
    expect(p.responseTimes, {'P1': 0, 'P2': 0, 'P3': 0});
    expect(p.averageResponse, 0);
    expect(p.result.averageWaiting, 2);
    expect(p.contextSwitches, 4);
  });

  test('Idle gaps count toward throughput but not direct process switches', () {
    final c = AlgorithmComparison.run([
      process('P1', 3, 2),
      process('P2', 8, 2),
    ]);
    for (final p in c.performances) {
      expect(p.throughput, 0.2);
      expect(p.averageResponse, 0);
      expect(p.contextSwitches, 0);
      expect(p.result.cpuUtilization, 40);
    }
  });

  test(
    'Best metric includes all ties; zero overhead gives equal utilization',
    () {
      final c = AlgorithmComparison.run(MockData.processes);
      expect(c.bestFor(ComparisonMetric.utilization).length, 8);
      expect(c.bestFor(ComparisonMetric.throughput).length, 8);
      final minimum = c.performances
          .map((p) => p.averageResponse)
          .reduce((a, b) => a < b ? a : b);
      expect(
        c
            .bestFor(ComparisonMetric.response)
            .every((p) => p.averageResponse == minimum),
        isTrue,
      );
      final single = AlgorithmComparison.run([process('P1', 0, 12)]);
      for (final metric in ComparisonMetric.values) {
        expect(single.bestFor(metric).length, 8);
      }
    },
  );

  test('Empty comparison has finite zeros and no winners', () {
    final c = AlgorithmComparison.run([]);
    for (final metric in ComparisonMetric.values) {
      expect(c.bestFor(metric), isEmpty);
      for (final p in c.performances) {
        expect(p.value(metric), 0);
      }
    }
  });

  test('Comparison uses scheduler validation and rejects invalid input', () {
    expect(
      () => AlgorithmComparison.run([process('P1', 0, 0)]),
      throwsArgumentError,
    );
    expect(
      () => AlgorithmComparison.run(MockData.processes, quantum: 0),
      throwsArgumentError,
    );
  });

  testWidgets('Comparison fits narrow mobile viewport and shows results', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComparisonScreen(
            processes: MockData.processes,
            onToggleTheme: () {},
            isDark: false,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Compare all algorithms'));
    await tester.pumpAndSettle();
    expect(find.text('Performance summary'), findsOneWidget);
    expect(find.text('Performance chart'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final detail = find.byKey(const ValueKey('comparison-detail-srtf'));
    await tester.ensureVisible(detail);
    await tester.pumpAndSettle();
    await tester.tap(detail);
    await tester.pumpAndSettle();
    final gantt = tester.widget<InteractiveGantt>(
      find.byType(InteractiveGantt),
    );
    expect(
      timeline(gantt.result),
      timeline(Scheduler.run(MockData.processes, SchedulingAlgorithm.srtf)),
    );
    expect(gantt.time, 26);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Comparison is independent of simulator and invalidates after edits',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1500, 1100);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const ProcessManagerApp());
      final simFinder = find.byType(SimulateScreen, skipOffstage: false);
      final sim = tester.widget<SimulateScreen>(simFinder);
      final result = Scheduler.run(sim.processes, SchedulingAlgorithm.fcfs);
      sim.onResultChanged(result);
      await tester.pump();
      tester.widget<SimulateScreen>(simFinder).onTimeChanged(4);
      await tester.pump();
      await tester.tap(find.text('Compare'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compare all algorithms'));
      await tester.pumpAndSettle();
      expect(find.text('Performance summary'), findsOneWidget);
      expect(tester.widget<SimulateScreen>(simFinder).result, same(result));
      expect(tester.widget<SimulateScreen>(simFinder).snapshot.time, 4);
      final manager = tester.widget<ProcessesScreen>(
        find.byType(ProcessesScreen, skipOffstage: false),
      );
      manager.onDeleteProcess('P1');
      await tester.pumpAndSettle();
      expect(find.text('Performance summary'), findsNothing);
      expect(
        find.text('4 processes · 8 algorithms · identical input'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Quantum changes invalidate the comparison until it is rerun', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComparisonScreen(
            processes: MockData.processes,
            onToggleTheme: () {},
            isDark: false,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Compare all algorithms'));
    await tester.pumpAndSettle();
    expect(find.text('Performance summary'), findsOneWidget);
    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('comparison-quantum')),
    );
    slider.onChanged!(4);
    await tester.pumpAndSettle();
    expect(find.text('Performance summary'), findsNothing);
    expect(find.text('RR / MLQ time quantum: 4 ms'), findsOneWidget);
    await tester.tap(find.text('Compare all algorithms'));
    await tester.pumpAndSettle();
    expect(find.text('Performance summary'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Empty comparison disables its run button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComparisonScreen(
            processes: const [],
            onToggleTheme: () {},
            isDark: false,
          ),
        ),
      ),
    );
    expect(
      tester.widget<GradientButton>(find.byType(GradientButton)).onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
}
