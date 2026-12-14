import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/data/scheduler.dart';
import 'package:schedulr/models/process_model.dart';

ProcessModel process(String id, int arrival, int burst, [int priority = 1]) =>
    ProcessModel(
      id: id,
      name: id,
      arrivalTime: arrival,
      burstTime: burst,
      priority: priority,
    );

List<String> timeline(SchedulingResult result) =>
    result.segments.map((s) => '${s.processId}:${s.start}-${s.end}').toList();

void expectMetrics(
  SchedulingResult result,
  List<int> completion,
  List<int> turnaround,
  List<int> waiting,
) {
  expect(result.metrics.map((m) => m.completion), completion);
  expect(result.metrics.map((m) => m.turnaround), turnaround);
  expect(result.metrics.map((m) => m.waiting), waiting);
  expect(
    result.averageWaiting,
    closeTo(waiting.reduce((a, b) => a + b) / waiting.length, 1e-9),
  );
  expect(
    result.averageTurnaround,
    closeTo(turnaround.reduce((a, b) => a + b) / turnaround.length, 1e-9),
  );
}

void main() {
  final workload = [
    process('P1', 0, 5, 2),
    process('P2', 1, 3, 1),
    process('P3', 2, 1, 3),
  ];

  test('FCFS: exact timeline and metrics', () {
    final r = Scheduler.run(workload, SchedulingAlgorithm.fcfs);
    expect(timeline(r), ['P1:0-5', 'P2:5-8', 'P3:8-9']);
    expectMetrics(r, [5, 8, 9], [5, 7, 7], [0, 4, 6]);
  });

  test('SJF: shortest available job, not shortest future job', () {
    final r = Scheduler.run(workload, SchedulingAlgorithm.sjf);
    expect(timeline(r), ['P1:0-5', 'P3:5-6', 'P2:6-9']);
    expectMetrics(r, [5, 9, 6], [5, 8, 4], [0, 5, 3]);
  });

  test('Priority: lower number wins, without preempting the current job', () {
    final input = [
      process('P1', 0, 5, 3),
      process('P2', 1, 3, 4),
      process('P3', 2, 1, 1),
    ];
    final r = Scheduler.run(input, SchedulingAlgorithm.priority);
    expect(timeline(r), ['P1:0-5', 'P3:5-6', 'P2:6-9']);
    expectMetrics(r, [5, 9, 6], [5, 8, 4], [0, 5, 3]);
  });

  test('Round Robin: quantum boundary arrivals join before requeue', () {
    final r = Scheduler.run(
      workload,
      SchedulingAlgorithm.roundRobin,
      quantum: 2,
    );
    expect(timeline(r), [
      'P1:0-2',
      'P2:2-4',
      'P3:4-5',
      'P1:5-7',
      'P2:7-8',
      'P1:8-9',
    ]);
    expectMetrics(r, [9, 8, 5], [9, 7, 3], [4, 4, 2]);
  });

  test('Round Robin: quantum one alternates ready jobs', () {
    final r = Scheduler.run(
      [process('P1', 0, 3), process('P2', 0, 2)],
      SchedulingAlgorithm.roundRobin,
      quantum: 1,
    );
    expect(timeline(r), ['P1:0-1', 'P2:1-2', 'P1:2-3', 'P2:3-4', 'P1:4-5']);
    expectMetrics(r, [5, 4], [5, 4], [2, 2]);
  });

  test('Round Robin: a large quantum produces FCFS order', () {
    final rr = Scheduler.run(
      workload,
      SchedulingAlgorithm.roundRobin,
      quantum: 10,
    );
    final fcfs = Scheduler.run(workload, SchedulingAlgorithm.fcfs);
    expect(timeline(rr), timeline(fcfs));
    expect(rr.averageWaiting, fcfs.averageWaiting);
  });

  for (final algorithm in SchedulingAlgorithm.values) {
    group(algorithm.name, () {
      test('empty workload returns zero metrics', () {
        final r = Scheduler.run([], algorithm);
        expect(r.segments, isEmpty);
        expect(r.metrics, isEmpty);
        expect(r.averageWaiting, 0);
        expect(r.averageTurnaround, 0);
        expect(r.cpuUtilization, 0);
        expect(r.busyTime, 0);
        expect(r.idleTime, 0);
        expect(r.totalTime, 0);
      });

      test('initial and intermediate idle time count toward utilization', () {
        final r = Scheduler.run([
          process('P1', 3, 2),
          process('P2', 7, 1),
        ], algorithm);
        expect(timeline(r), ['IDLE:0-3', 'P1:3-5', 'IDLE:5-7', 'P2:7-8']);
        expectMetrics(r, [5, 8], [2, 1], [0, 0]);
        expect(r.busyTime, 3);
        expect(r.idleTime, 5);
        expect(r.totalTime, 8);
        expect(r.cpuUtilization, 37.5);
      });

      test('single process: no waiting and contiguous segments merge', () {
        final r = Scheduler.run([process('P1', 2, 5)], algorithm, quantum: 1);
        expect(timeline(r), ['IDLE:0-2', 'P1:2-7']);
        expectMetrics(r, [7], [5], [0]);
        expect(r.cpuUtilization, closeTo(500 / 7, 1e-9));
      });

      test(
        'equal arrival, burst and priority use input order, not ID text',
        () {
          final input = [
            process('P2', 0, 1),
            process('P10', 0, 1),
            process('P1', 0, 1),
          ];
          final r = Scheduler.run(input, algorithm);
          expect(timeline(r), ['P2:0-1', 'P10:1-2', 'P1:2-3']);
          expect(input.map((p) => p.id), ['P2', 'P10', 'P1']);
        },
      );

      test('timeline and metrics satisfy conservation for mixed arrivals', () {
        final input = [
          process('P3', 9, 4, 3),
          process('P1', 2, 5, 2),
          process('P2', 3, 2, 1),
          process('P4', 20, 1),
        ];
        final r = Scheduler.run(input, algorithm, quantum: 2);
        var cursor = 0;
        final executed = <String, int>{};
        for (final s in r.segments) {
          expect(s.start, cursor);
          expect(s.end, greaterThan(s.start));
          cursor = s.end;
          if (s.processId == Scheduler.idleProcessId) {
            continue;
          }
          final p = input.singleWhere((p) => p.id == s.processId);
          expect(s.start, greaterThanOrEqualTo(p.arrivalTime));
          executed[p.id] = (executed[p.id] ?? 0) + s.end - s.start;
        }
        for (final m in r.metrics) {
          expect(executed[m.process.id], m.process.burstTime);
          expect(
            m.completion,
            r.segments.lastWhere((s) => s.processId == m.process.id).end,
          );
          expect(m.turnaround, m.completion - m.process.arrivalTime);
          expect(m.waiting, m.turnaround - m.process.burstTime);
          expect(m.waiting, greaterThanOrEqualTo(0));
        }
        expect(r.metrics.length, input.length);
        expect(r.busyTime, 12);
        expect(r.totalTime, cursor);
        expect(r.busyTime + r.idleTime, cursor);
        expect(r.cpuUtilization, closeTo(1200 / cursor, 1e-9));
        expect(input.first.id, 'P3');
      });

      test('rejects invalid or duplicate process data', () {
        for (final bad in <List<ProcessModel>>[
          [process('P1', 0, 1), process('P1', 1, 1)],
          [process('', 0, 1)],
          [process(' P1', 0, 1)],
          [process('IDLE', 0, 1)],
          [process('idle', 0, 1)],
          [process('P1', -1, 1)],
          [process('P1', 0, 0)],
          [process('P1', 0, -2)],
          [process('P1', 0, 1, 0)],
          [process('P1', 0, 1, -1)],
          [process('P1', Scheduler.maxInputValue + 1, 1)],
          [process('P1', 0, Scheduler.maxTotalBurst + 1)],
          [process('P1', 0, 1, Scheduler.maxInputValue + 1)],
          [process('P1', 0, Scheduler.maxTotalBurst), process('P2', 0, 1)],
          List.generate(
            Scheduler.maxProcesses + 1,
            (i) => process('P$i', 0, 1),
          ),
        ]) {
          expect(
            () => Scheduler.run(bad, algorithm),
            throwsArgumentError,
            reason: 'Invalid data: ${bad.map((p) => p.id)}',
          );
        }
      });
    });
  }

  test('nonpositive Round Robin quantum is rejected, even for empty input', () {
    for (final quantum in [0, -1]) {
      expect(
        () => Scheduler.run(
          workload,
          SchedulingAlgorithm.roundRobin,
          quantum: quantum,
        ),
        throwsArgumentError,
      );
      expect(
        () =>
            Scheduler.run([], SchedulingAlgorithm.roundRobin, quantum: quantum),
        throwsArgumentError,
      );
    }
  });

  test('maximum allowed values are accepted', () {
    final r = Scheduler.run(
      [
        process(
          'P1',
          Scheduler.maxInputValue,
          Scheduler.maxTotalBurst,
          Scheduler.maxInputValue,
        ),
      ],
      SchedulingAlgorithm.roundRobin,
      quantum: 1,
    );
    expect(r.busyTime, Scheduler.maxTotalBurst);
    expect(r.idleTime, Scheduler.maxInputValue);
    expect(r.metrics.single.waiting, 0);
  });

  test('results are immutable and input list is not reordered', () {
    final input = [process('P2', 2, 2), process('P1', 0, 1)];
    final r = Scheduler.run(input, SchedulingAlgorithm.fcfs);
    expect(input.first.id, 'P2');
    expect(() => r.segments.clear(), throwsUnsupportedError);
    expect(() => r.metrics.clear(), throwsUnsupportedError);
  });
}
