import 'dart:collection';

import '../models/process_model.dart';

enum SchedulingAlgorithm { fcfs, sjf, priority, roundRobin }

class GanttSegment {
  final String processId;
  final int start;
  final int end;

  const GanttSegment(this.processId, this.start, this.end);
}

class ProcessMetric {
  final ProcessModel process;
  final int completion;
  final int turnaround;
  final int waiting;

  const ProcessMetric({
    required this.process,
    required this.completion,
    required this.turnaround,
    required this.waiting,
  });
}

class SchedulingResult {
  final List<GanttSegment> segments;
  final List<ProcessMetric> metrics;
  final double averageWaiting;
  final double averageTurnaround;
  final double cpuUtilization;

  final int busyTime;
  final int idleTime;
  final int totalTime;

  const SchedulingResult({
    required this.segments,
    required this.metrics,
    required this.averageWaiting,
    required this.averageTurnaround,
    required this.cpuUtilization,
    this.busyTime = 0,
    this.idleTime = 0,
    this.totalTime = 0,
  });
}

class Scheduler {
  static const String idleProcessId = 'IDLE';

  // Educational workload limits keep synchronous simulations and charts bounded.
  static const int maxInputValue = 10000;
  static const int maxTotalBurst = 2000;
  static const int maxProcesses = 200;

  static SchedulingResult run(
    List<ProcessModel> input,
    SchedulingAlgorithm algorithm, {
    int quantum = 2,
  }) {
    _validate(input, algorithm, quantum);
    if (input.isEmpty) {
      return const SchedulingResult(
        segments: [],
        metrics: [],
        averageWaiting: 0,
        averageTurnaround: 0,
        cpuUtilization: 0,
      );
    }

    // For equal arrival times, preserve the process manager's insertion order.
    final inputOrder = <String, int>{
      for (var i = 0; i < input.length; i++) input[i].id: i,
    };
    int byArrival(ProcessModel a, ProcessModel b) {
      final arrival = a.arrivalTime.compareTo(b.arrivalTime);
      return arrival != 0
          ? arrival
          : inputOrder[a.id]!.compareTo(inputOrder[b.id]!);
    }

    final processes = List<ProcessModel>.of(input)..sort(byArrival);
    final segments = <GanttSegment>[];
    final completion = <String, int>{};
    var time = 0;

    void addSegment(String processId, int start, int end) {
      if (end <= start) return;
      // Preserve the existing compact Gantt representation. Consecutive
      // slices of the same process are shown as a single uninterrupted run.
      if (segments.isNotEmpty &&
          segments.last.processId == processId &&
          segments.last.end == start) {
        final previous = segments.removeLast();
        segments.add(GanttSegment(processId, previous.start, end));
      } else {
        segments.add(GanttSegment(processId, start, end));
      }
    }

    void advanceIdle(int nextArrival) {
      addSegment(idleProcessId, time, nextArrival);
      time = nextArrival;
    }

    if (algorithm == SchedulingAlgorithm.roundRobin) {
      final remaining = <String, int>{
        for (final process in processes) process.id: process.burstTime,
      };
      final ready = Queue<ProcessModel>();
      var next = 0;

      void admitArrivals() {
        while (next < processes.length &&
            processes[next].arrivalTime <= time) {
          ready.addLast(processes[next++]);
        }
      }

      while (completion.length < processes.length) {
        admitArrivals();
        if (ready.isEmpty) {
          advanceIdle(processes[next].arrivalTime);
          continue;
        }
        final process = ready.removeFirst();
        final left = remaining[process.id]!;
        final duration = left < quantum ? left : quantum;
        final start = time;
        time += duration;
        remaining[process.id] = left - duration;
        addSegment(process.id, start, time);

        // Arrivals at the end of a slice enter before its unfinished process.
        admitArrivals();
        if (remaining[process.id] == 0) {
          completion[process.id] = time;
        } else {
          ready.addLast(process);
        }
      }
    } else {
      final pending = List<ProcessModel>.of(processes);
      while (pending.isNotEmpty) {
        final ready = pending.where((p) => p.arrivalTime <= time).toList();
        if (ready.isEmpty) {
          // Removing entries does not change the pending list's arrival order.
          advanceIdle(pending.first.arrivalTime);
          continue;
        }
        ready.sort((a, b) {
          final comparison = switch (algorithm) {
            SchedulingAlgorithm.sjf => a.burstTime.compareTo(b.burstTime),
            SchedulingAlgorithm.priority => a.priority.compareTo(b.priority),
            _ => 0,
          };
          return comparison != 0 ? comparison : byArrival(a, b);
        });
        final process = ready.first;
        final start = time;
        time += process.burstTime;
        addSegment(process.id, start, time);
        completion[process.id] = time;
        pending.remove(process);
      }
    }

    final metrics = processes.map((process) {
      final finish = completion[process.id]!;
      final turnaround = finish - process.arrivalTime;
      return ProcessMetric(
        process: process,
        completion: finish,
        turnaround: turnaround,
        waiting: turnaround - process.burstTime,
      );
    }).toList();
    final averageWaiting =
        metrics.fold<int>(0, (sum, m) => sum + m.waiting) / metrics.length;
    final averageTurnaround =
        metrics.fold<int>(0, (sum, m) => sum + m.turnaround) / metrics.length;
    final busyTime = segments
        .where((s) => s.processId != idleProcessId)
        .fold<int>(0, (sum, s) => sum + s.end - s.start);
    final idleTime = segments
        .where((s) => s.processId == idleProcessId)
        .fold<int>(0, (sum, s) => sum + s.end - s.start);

    return SchedulingResult(
      segments: List.unmodifiable(segments),
      metrics: List.unmodifiable(metrics),
      averageWaiting: averageWaiting,
      averageTurnaround: averageTurnaround,
      cpuUtilization: busyTime / time * 100,
      busyTime: busyTime,
      idleTime: idleTime,
      totalTime: time,
    );
  }

  static void _validate(
    List<ProcessModel> input,
    SchedulingAlgorithm algorithm,
    int quantum,
  ) {
    if (algorithm == SchedulingAlgorithm.roundRobin && quantum < 1) {
      throw ArgumentError('Round Robin quantum must be at least 1.');
    }
    if (input.length > maxProcesses) {
      throw ArgumentError('Use at most $maxProcesses processes per simulation.');
    }
    final ids = <String>{};
    var totalBurst = 0;
    for (final process in input) {
      final id = process.id;
      if (id.trim().isEmpty || id != id.trim() ||
          id.toUpperCase() == idleProcessId) {
        throw ArgumentError('Process ID must be nonempty, trimmed and not IDLE.');
      }
      if (!ids.add(id)) {
        throw ArgumentError('Duplicate process ID: $id.');
      }
      if (process.arrivalTime < 0 || process.arrivalTime > maxInputValue) {
        throw ArgumentError('$id arrival time must be 0–$maxInputValue.');
      }
      if (process.burstTime < 1 || process.burstTime > maxTotalBurst) {
        throw ArgumentError('$id burst time must be 1–$maxTotalBurst.');
      }
      if (process.priority < 1 || process.priority > maxInputValue) {
        throw ArgumentError('$id priority must be 1–$maxInputValue.');
      }
      totalBurst += process.burstTime;
      if (totalBurst > maxTotalBurst) {
        throw ArgumentError('Combined burst time must not exceed $maxTotalBurst ms.');
      }
    }
  }
}
