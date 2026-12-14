import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/data/mock_data.dart';
import 'package:schedulr/data/ready_queue.dart';
import 'package:schedulr/data/scheduler.dart';
import 'package:schedulr/data/simulation_snapshot.dart';
import 'package:schedulr/main.dart';
import 'package:schedulr/models/process_model.dart';
import 'package:schedulr/screens/simulate_screen.dart';
import 'package:schedulr/widgets/interactive_gantt.dart';

const _play = ValueKey('playback-toggle');

Future<void> _openSimulation(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const ProcessManagerApp());
  await tester.tap(find.text('Simulation'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Run Simulation'));
  await tester.pumpAndSettle();
}

int _clock(WidgetTester tester) => tester
    .widget<SimulateScreen>(find.byType(SimulateScreen, skipOffstage: false))
    .snapshot
    .time;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  testWidgets('Navigation rail branding fits desktop widths', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final width in [1260.0, 1500.0]) {
      tester.view.physicalSize = Size(width, 1100);
      await tester.pumpWidget(const ProcessManagerApp());
      await tester.pump();
      expect(
        tester.takeException(),
        isNull,
        reason: 'The app should not overflow at a viewport width of $width px.',
      );
    }
  });

  test('Ready queue uses current SJF and priority dispatch ordering', () {
    final input = MockData.processes;
    final sjf = Scheduler.run(input, SchedulingAlgorithm.sjf);
    final priority = Scheduler.run(input, SchedulingAlgorithm.priority);
    expect(
      readyQueue(
        SimulationSnapshot.at(input, sjf, 4),
        sjf,
        SchedulingAlgorithm.sjf,
      ),
      ['P3', 'P5', 'P2', 'P4'],
    );
    expect(
      readyQueue(
        SimulationSnapshot.at(input, priority, 4),
        priority,
        SchedulingAlgorithm.priority,
      ),
      ['P2', 'P4', 'P3', 'P5'],
    );
  });

  test('Round Robin ready queue respects requeue and arrivals', () {
    final input = MockData.processes;
    final result = Scheduler.run(
      input,
      SchedulingAlgorithm.roundRobin,
      quantum: 2,
    );
    expect(
      readyQueue(
        SimulationSnapshot.at(input, result, 2),
        result,
        SchedulingAlgorithm.roundRobin,
      ),
      ['P3', 'P1'],
    );
    expect(
      readyQueue(
        SimulationSnapshot.at(input, result, 4),
        result,
        SchedulingAlgorithm.roundRobin,
      ),
      ['P1', 'P4', 'P5', 'P2'],
    );
  });

  testWidgets('Play, pause, resume, speed, and reset operate on shared clock', (
    tester,
  ) async {
    await _openSimulation(tester);
    final play = find.byKey(_play);
    expect(_clock(tester), 0);
    await _tap(tester, play);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_clock(tester), 1);
    await _tap(tester, play);
    await tester.pump(const Duration(seconds: 2));
    expect(_clock(tester), 1);
    await _tap(tester, find.text('4×'));
    await _tap(tester, play);
    await tester.pump(const Duration(milliseconds: 250));
    expect(_clock(tester), 3);
    await _tap(tester, find.text('Reset clock'));
    await tester.pump(const Duration(seconds: 1));
    expect(_clock(tester), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Playback pauses on navigation and manual step', (tester) async {
    await _openSimulation(tester);
    final play = find.byKey(_play);
    await _tap(tester, play);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_clock(tester), 1);
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(_clock(tester), 1);
    await tester.tap(find.text('Simulation'));
    await tester.pumpAndSettle();
    await _tap(tester, play);
    await _tap(tester, find.text('Next ms'));
    await tester.pump(const Duration(seconds: 2));
    expect(_clock(tester), 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Playback stops at completion and replay restarts at zero', (
    tester,
  ) async {
    await _openSimulation(tester);
    final play = find.byKey(_play);
    await _tap(tester, find.text('Finish'));
    await _tap(tester, find.text('Previous ms'));
    expect(_clock(tester), 25);
    await _tap(tester, play);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_clock(tester), 26);
    await tester.pump(const Duration(seconds: 1));
    expect(_clock(tester), 26);
    await _tap(tester, play);
    expect(_clock(tester), 0);
    await _tap(tester, play);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Live Gantt fills proportionally and full view exposes future blocks',
    (tester) async {
      const input = [
        ProcessModel(
          id: 'P1',
          name: 'First',
          burstTime: 4,
          arrivalTime: 0,
          priority: 1,
        ),
        ProcessModel(
          id: 'P2',
          name: 'Second',
          burstTime: 2,
          arrivalTime: 0,
          priority: 2,
        ),
      ];
      final result = Scheduler.run(input, SchedulingAlgorithm.fcfs);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InteractiveGantt(result: result, time: 2, onInspect: () {}),
          ),
        ),
      );
      final first = find.byKey(const ValueKey('gantt-segment-0'));
      final second = find.byKey(const ValueKey('gantt-segment-1'));
      expect(tester.getSize(first).width, 208);
      expect(second, findsNothing);
      final fraction = find.ancestor(
        of: find.byKey(const ValueKey('gantt-fill-0')),
        matching: find.byType(FractionallySizedBox),
      );
      expect(tester.widget<FractionallySizedBox>(fraction).widthFactor, 0.5);
      await _tap(tester, find.text('Full schedule'));
      expect(tester.getSize(second).width, 104);
      await _tap(tester, find.text('Live timeline'));
      expect(second, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Idle block details pause playback and show correct elapsed time',
    (tester) async {
      const input = [
        ProcessModel(
          id: 'P1',
          name: 'Late',
          burstTime: 2,
          arrivalTime: 3,
          priority: 1,
        ),
      ];
      final result = Scheduler.run(input, SchedulingAlgorithm.fcfs);
      var inspected = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InteractiveGantt(
              result: result,
              time: 1,
              onInspect: () => inspected = true,
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('gantt-segment-0')));
      await tester.pumpAndSettle();
      expect(inspected, isTrue);
      expect(find.text('CPU idle'), findsOneWidget);
      expect(find.text('Elapsed in interval: 1 ms'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
