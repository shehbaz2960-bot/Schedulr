import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/data/scheduler.dart';
import 'package:schedulr/data/simulation_snapshot.dart';
import 'package:schedulr/models/process_model.dart';

const input = [
  ProcessModel(
    id: 'P1',
    name: 'First',
    burstTime: 5,
    arrivalTime: 0,
    priority: 1,
  ),
  ProcessModel(
    id: 'P2',
    name: 'Second',
    burstTime: 3,
    arrivalTime: 1,
    priority: 2,
  ),
  ProcessModel(
    id: 'P3',
    name: 'Third',
    burstTime: 1,
    arrivalTime: 2,
    priority: 3,
  ),
];

void main() {
  test(
    'Before running, arrival-zero is ready and future jobs are not arrived',
    () {
      final snap = SimulationSnapshot.at(input, null, 100);
      expect(snap.time, 0);
      expect(snap.runningId, isNull);
      expect(snap.processes.map((p) => p.status), [
        ProcessStatus.ready,
        ProcessStatus.notArrived,
        ProcessStatus.notArrived,
      ]);
      expect(snap.processes.map((p) => p.remainingTime), [5, 3, 1]);
      expect(snap.isFinished, isFalse);
    },
  );

  test('FCFS changes state at the exact arrival and completion boundary', () {
    final result = Scheduler.run(input, SchedulingAlgorithm.fcfs);
    final at0 = SimulationSnapshot.at(input, result, 0);
    expect(at0.runningId, 'P1');
    final at1 = SimulationSnapshot.at(input, result, 1);
    expect(at1.processes[0].remainingTime, 4);
    expect(at1.processes[1].status, ProcessStatus.ready);
    final at5 = SimulationSnapshot.at(input, result, 5);
    expect(at5.runningId, 'P2');
    expect(at5.processes[0].status, ProcessStatus.completed);
    expect(at5.processes[0].completionTime, 5);
    expect(at5.processes[1].remainingTime, 3);
  });

  test('Round Robin retains remaining burst across preemption', () {
    final result = Scheduler.run(
      input,
      SchedulingAlgorithm.roundRobin,
      quantum: 2,
    );
    final at2 = SimulationSnapshot.at(input, result, 2);
    expect(at2.runningId, 'P2');
    expect(at2.processes[0].status, ProcessStatus.ready);
    expect(at2.processes[0].remainingTime, 3);
    expect(at2.processes[2].status, ProcessStatus.ready);
    final at6 = SimulationSnapshot.at(input, result, 6);
    expect(at6.runningId, 'P1');
    expect(at6.processes[0].remainingTime, 2);
    expect(at6.processes[2].completionTime, 5);
  });

  test('Idle periods are not mistaken for an executing process', () {
    const delayed = [
      ProcessModel(
        id: 'A',
        name: 'A',
        burstTime: 2,
        arrivalTime: 3,
        priority: 1,
      ),
      ProcessModel(
        id: 'B',
        name: 'B',
        burstTime: 2,
        arrivalTime: 8,
        priority: 1,
      ),
    ];
    final result = Scheduler.run(delayed, SchedulingAlgorithm.fcfs);
    final initial = SimulationSnapshot.at(delayed, result, 0);
    expect(initial.isIdle, isTrue);
    expect(
      initial.processes.every((p) => p.status == ProcessStatus.notArrived),
      isTrue,
    );
    final between = SimulationSnapshot.at(delayed, result, 6);
    expect(between.isIdle, isTrue);
    expect(between.processes.first.completionTime, 5);
    expect(between.processes.last.status, ProcessStatus.notArrived);
    expect(SimulationSnapshot.at(delayed, result, 8).runningId, 'B');
  });

  test('Clock clamps to bounds and snapshots can move backwards', () {
    final result = Scheduler.run(input, SchedulingAlgorithm.fcfs);
    final finish = SimulationSnapshot.at(input, result, 100);
    expect(finish.time, 9);
    expect(finish.isFinished, isTrue);
    expect(finish.isIdle, isFalse);
    expect(finish.runningId, isNull);
    expect(
      finish.processes.every(
        (p) => p.status == ProcessStatus.completed && p.remainingTime == 0,
      ),
      isTrue,
    );
    final reset = SimulationSnapshot.at(input, result, -1);
    expect(reset.time, 0);
    expect(reset.runningId, 'P1');
    expect(reset.processes.every((p) => p.completionTime == null), isTrue);
  });

  for (final algorithm in SchedulingAlgorithm.values) {
    test(
      '$algorithm: runtime state conserves burst and matches completion metrics',
      () {
        final result = Scheduler.run(input, algorithm);
        for (var t = 0; t <= result.totalTime; t++) {
          final snap = SimulationSnapshot.at(input, result, t);
          expect(
            snap.processes
                .where((p) => p.status == ProcessStatus.running)
                .length,
            lessThanOrEqualTo(1),
          );
          expect(
            snap.processes.fold<int>(0, (sum, p) => sum + p.remainingTime!),
            9 - t,
          );
          for (final view in snap.processes) {
            final metric = result.metrics.firstWhere(
              (m) => m.process.id == view.id,
            );
            expect(
              view.status == ProcessStatus.completed,
              t >= metric.completion,
            );
            expect(
              view.completionTime,
              t >= metric.completion ? metric.completion : null,
            );
          }
        }
        expect(input.every((p) => p.remainingTime == null), isTrue);
      },
    );
  }
}
