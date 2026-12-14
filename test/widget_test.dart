import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/main.dart';
import 'package:schedulr/data/scheduler.dart';
import 'package:schedulr/models/process_model.dart';
import 'package:schedulr/screens/add_process_screen.dart';
import 'package:schedulr/screens/home_screen.dart';
import 'package:schedulr/screens/processes_screen.dart';
import 'package:schedulr/screens/simulate_screen.dart';
import 'package:schedulr/widgets/gradient_button.dart';

void main() {
  testWidgets('Schedulr app starts', (WidgetTester tester) async {
    await tester.pumpWidget(const ProcessManagerApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('GradientButton fits a 190 pixel container', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 190,
              child: GradientButton(
                text: 'Run Simulation',
                icon: Icons.play_arrow_rounded,
                onPressed: () => pressed = true,
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Run Simulation'));
    await tester.pump();
    expect(pressed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A name-only edit invalidates the previous simulation', (
    tester,
  ) async {
    await tester.pumpWidget(const ProcessManagerApp());
    final simulationFinder = find.byType(SimulateScreen, skipOffstage: false);
    final processFinder = find.byType(ProcessesScreen, skipOffstage: false);
    final before = tester.widget<SimulateScreen>(simulationFinder);
    final result = Scheduler.run(before.processes, SchedulingAlgorithm.fcfs);
    before.onResultChanged(result);
    await tester.pump();
    expect(
      tester.widget<HomeScreen>(find.byType(HomeScreen)).lastResult,
      same(result),
    );

    final manager = tester.widget<ProcessesScreen>(processFinder);
    final old = manager.processes.first;
    manager.onEditProcess(
      ProcessModel(
        id: old.id,
        name: 'Renamed process',
        arrivalTime: old.arrivalTime,
        burstTime: old.burstTime,
        priority: old.priority,
        status: old.status,
      ),
    );
    await tester.pump();
    final after = tester.widget<SimulateScreen>(simulationFinder);
    expect(after.key, isNot(before.key));
    expect(after.processes.first.name, 'Renamed process');
    expect(
      tester.widget<HomeScreen>(find.byType(HomeScreen)).lastResult,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Simulation clock updates shared process state and resets on edit',
    (tester) async {
      await tester.pumpWidget(const ProcessManagerApp());
      final simFinder = find.byType(SimulateScreen, skipOffstage: false);
      final managerFinder = find.byType(ProcessesScreen, skipOffstage: false);
      final sim = tester.widget<SimulateScreen>(simFinder);
      sim.onResultChanged(
        Scheduler.run(sim.processes, SchedulingAlgorithm.fcfs),
      );
      await tester.pump();
      tester.widget<SimulateScreen>(simFinder).onTimeChanged(8);
      await tester.pump();
      final manager = tester.widget<ProcessesScreen>(managerFinder);
      expect(manager.simulationTime, 8);
      expect(manager.processes.first.status, ProcessStatus.completed);
      expect(manager.processes.first.completionTime, 8);
      expect(manager.processes[1].status, ProcessStatus.running);
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).simulationTime,
        8,
      );
      manager.onDeleteProcess('P1');
      await tester.pump();
      final reset = tester.widget<SimulateScreen>(simFinder);
      expect(reset.result, isNull);
      expect(reset.snapshot.time, 0);
      expect(reset.snapshot.runningId, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Deleting the first process immediately renumbers survivors', (
    tester,
  ) async {
    await tester.pumpWidget(const ProcessManagerApp());
    final managerFinder = find.byType(ProcessesScreen, skipOffstage: false);
    final simFinder = find.byType(SimulateScreen, skipOffstage: false);
    final original = List<ProcessModel>.of(
      tester.widget<SimulateScreen>(simFinder).processes,
    );
    tester.widget<ProcessesScreen>(managerFinder).onDeleteProcess('P1');
    await tester.pump();
    final remaining = tester.widget<SimulateScreen>(simFinder).processes;
    expect(remaining.map((p) => p.id), orderedEquals(['P1', 'P2', 'P3', 'P4']));
    for (var i = 0; i < remaining.length; i++) {
      expect(remaining[i].name, original[i + 1].name);
      expect(remaining[i].arrivalTime, original[i + 1].arrivalTime);
      expect(remaining[i].burstTime, original[i + 1].burstTime);
      expect(remaining[i].priority, original[i + 1].priority);
    }
    expect(
      tester.widget<ProcessesScreen>(managerFinder).processes.map((p) => p.id),
      orderedEquals(['P1', 'P2', 'P3', 'P4']),
    );
    expect(
      tester
          .widget<HomeScreen>(find.byType(HomeScreen))
          .processes
          .map((p) => p.id),
      orderedEquals(['P1', 'P2', 'P3', 'P4']),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Middle deletions compact IDs and new processes append in order',
    (tester) async {
      await tester.pumpWidget(const ProcessManagerApp());
      final managerFinder = find.byType(ProcessesScreen, skipOffstage: false);
      final addFinder = find.byType(AddProcessScreen, skipOffstage: false);
      final simFinder = find.byType(SimulateScreen, skipOffstage: false);
      const input = ProcessModel(
        id: '',
        name: 'New process',
        burstTime: 2,
        arrivalTime: 0,
        priority: 1,
      );

      tester.widget<ProcessesScreen>(managerFinder).onDeleteProcess('P4');
      await tester.pump();
      tester.widget<ProcessesScreen>(managerFinder).onDeleteProcess('P2');
      await tester.pump();
      final remaining = tester.widget<SimulateScreen>(simFinder).processes;
      expect(remaining.map((p) => p.id), orderedEquals(['P1', 'P2', 'P3']));
      expect(
        remaining.map((p) => p.name),
        orderedEquals(['Database Worker', 'Music Player', 'System Update']),
      );

      for (final expectedId in ['P4', 'P5', 'P6']) {
        tester.widget<AddProcessScreen>(addFinder).onSave(input);
        await tester.pump();
        final processes = tester.widget<SimulateScreen>(simFinder).processes;
        expect(processes.last.id, expectedId);
        expect(processes.map((p) => p.id).toSet().length, processes.length);
      }
      expect(
        tester.widget<SimulateScreen>(simFinder).processes.map((p) => p.id),
        orderedEquals(['P1', 'P2', 'P3', 'P4', 'P5', 'P6']),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Deleting all processes restarts numbering at P1', (
    tester,
  ) async {
    await tester.pumpWidget(const ProcessManagerApp());
    final managerFinder = find.byType(ProcessesScreen, skipOffstage: false);
    final addFinder = find.byType(AddProcessScreen, skipOffstage: false);
    final simFinder = find.byType(SimulateScreen, skipOffstage: false);
    while (tester.widget<ProcessesScreen>(managerFinder).processes.isNotEmpty) {
      tester.widget<ProcessesScreen>(managerFinder).onDeleteProcess('P1');
      await tester.pump();
    }
    expect(tester.widget<SimulateScreen>(simFinder).processes, isEmpty);

    const input = ProcessModel(
      id: '',
      name: 'New process',
      burstTime: 2,
      arrivalTime: 0,
      priority: 1,
    );
    for (var i = 0; i < 2; i++) {
      tester.widget<AddProcessScreen>(addFinder).onSave(input);
      await tester.pump();
    }
    expect(
      tester.widget<SimulateScreen>(simFinder).processes.map((p) => p.id),
      orderedEquals(['P1', 'P2']),
    );
    expect(tester.takeException(), isNull);
  });
}
