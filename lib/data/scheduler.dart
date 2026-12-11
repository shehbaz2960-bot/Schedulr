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

  static SchedulingResult run(
      List<ProcessModel> input,
      SchedulingAlgorithm algorithm, {
        int quantum = 2,
      }) {
    if (input.isEmpty) {
      return const SchedulingResult(
        segments: [],
        metrics: [],
        averageWaiting: 0,
        averageTurnaround: 0,
        cpuUtilization: 0,
      );
    }

    final processes = List<ProcessModel>.from(input)
      ..sort((a, b) {
        final arrival = a.arrivalTime.compareTo(b.arrivalTime);

        if (arrival != 0) {
          return arrival;
        }

        return a.id.compareTo(b.id);
      });

    final segments = <GanttSegment>[];
    final completion = <String, int>{};

    var time = 0;

    void addSegment(String processId, int start, int end) {
      if (end <= start) return;

      // Join adjacent pieces belonging to the same process.
      if (segments.isNotEmpty &&
          segments.last.processId == processId &&
          segments.last.end == start) {
        final previous = segments.removeLast();

        segments.add(
          GanttSegment(
            processId,
            previous.start,
            end,
          ),
        );
      } else {
        segments.add(
          GanttSegment(
            processId,
            start,
            end,
          ),
        );
      }
    }

    void moveToTime(int newTime) {
      if (newTime > time) {
        // There was no process ready, so the CPU was idle.
        addSegment(
          idleProcessId,
          time,
          newTime,
        );

        time = newTime;
      }
    }

    // ---------------------------------------------------------
    // ROUND ROBIN
    // ---------------------------------------------------------

    if (algorithm == SchedulingAlgorithm.roundRobin) {
      final remaining = <String, int>{
        for (final process in processes)
          process.id: process.burstTime,
      };

      final queue = <ProcessModel>[];

      var next = 0;

      final safeQuantum = quantum < 1 ? 1 : quantum;

      while (completion.length < processes.length) {
        // Add every process that has arrived.
        while (next < processes.length &&
            processes[next].arrivalTime <= time) {
          queue.add(processes[next]);
          next++;
        }

        // Nothing is currently ready.
        if (queue.isEmpty) {
          if (next < processes.length) {
            moveToTime(
              processes[next].arrivalTime,
            );

            continue;
          }

          break;
        }

        final process = queue.removeAt(0);

        final remainingTime =
            remaining[process.id] ?? 0;

        if (remainingTime <= 0) {
          completion[process.id] = time;
          continue;
        }

        final start = time;

        final runFor = remainingTime < safeQuantum
            ? remainingTime
            : safeQuantum;

        time += runFor;

        remaining[process.id] =
            remainingTime - runFor;

        addSegment(
          process.id,
          start,
          time,
        );

        // Processes may have arrived during the current time slice.
        while (next < processes.length &&
            processes[next].arrivalTime <= time) {
          queue.add(processes[next]);
          next++;
        }

        if (remaining[process.id] == 0) {
          completion[process.id] = time;
        } else {
          queue.add(process);
        }
      }
    }

    // ---------------------------------------------------------
    // FCFS / SJF / PRIORITY
    // ---------------------------------------------------------

    else {
      final done = <String>{};

      while (done.length < processes.length) {
        final available = processes
            .where(
              (process) =>
          !done.contains(process.id) &&
              process.arrivalTime <= time,
        )
            .toList();

        // CPU has nothing to execute.
        if (available.isEmpty) {
          final future = processes
              .where(
                (process) =>
            !done.contains(process.id),
          )
              .map(
                (process) => process.arrivalTime,
          )
              .reduce(
                (a, b) => a < b ? a : b,
          );

          moveToTime(future);

          continue;
        }

        // -------------------------
        // SJF
        // -------------------------

        if (algorithm == SchedulingAlgorithm.sjf) {
          available.sort((a, b) {
            final burst =
            a.burstTime.compareTo(b.burstTime);

            if (burst != 0) {
              return burst;
            }

            final arrival =
            a.arrivalTime.compareTo(b.arrivalTime);

            if (arrival != 0) {
              return arrival;
            }

            return a.id.compareTo(b.id);
          });
        }

        // -------------------------
        // PRIORITY
        // Lower number = higher priority
        // -------------------------

        else if (algorithm ==
            SchedulingAlgorithm.priority) {
          available.sort((a, b) {
            final priority =
            a.priority.compareTo(b.priority);

            if (priority != 0) {
              return priority;
            }

            final arrival =
            a.arrivalTime.compareTo(b.arrivalTime);

            if (arrival != 0) {
              return arrival;
            }

            return a.id.compareTo(b.id);
          });
        }

        // -------------------------
        // FCFS
        // -------------------------

        else {
          available.sort((a, b) {
            final arrival =
            a.arrivalTime.compareTo(b.arrivalTime);

            if (arrival != 0) {
              return arrival;
            }

            return a.id.compareTo(b.id);
          });
        }

        final process = available.first;

        final start = time;

        time += process.burstTime;

        addSegment(
          process.id,
          start,
          time,
        );

        completion[process.id] = time;

        done.add(process.id);
      }
    }

    // ---------------------------------------------------------
    // PROCESS METRICS
    // ---------------------------------------------------------

    final metrics = processes.map((process) {
      final finish =
          completion[process.id] ??
              process.arrivalTime + process.burstTime;

      final turnaround =
          finish - process.arrivalTime;

      final waiting =
          turnaround - process.burstTime;

      return ProcessMetric(
        process: process,
        completion: finish,
        turnaround: turnaround,
        waiting: waiting,
      );
    }).toList();

    final averageWaiting =
        metrics.fold<int>(
          0,
              (sum, metric) =>
          sum + metric.waiting,
        ) /
            metrics.length;

    final averageTurnaround =
        metrics.fold<int>(
          0,
              (sum, metric) =>
          sum + metric.turnaround,
        ) /
            metrics.length;

    // ---------------------------------------------------------
    // CPU UTILIZATION
    // ---------------------------------------------------------

    final busyTime = segments
        .where(
          (segment) =>
      segment.processId != idleProcessId,
    )
        .fold<int>(
      0,
          (sum, segment) =>
      sum + (segment.end - segment.start),
    );

    final idleTime = segments
        .where(
          (segment) =>
      segment.processId == idleProcessId,
    )
        .fold<int>(
      0,
          (sum, segment) =>
      sum + (segment.end - segment.start),
    );

    final totalTime =
    segments.isEmpty
        ? 0
        : segments.last.end;

    final cpuUtilization =
    totalTime <= 0
        ? 0.0
        : (busyTime / totalTime) * 100.0;

    return SchedulingResult(
      segments: segments,
      metrics: metrics,
      averageWaiting: averageWaiting,
      averageTurnaround: averageTurnaround,
      cpuUtilization: cpuUtilization,
      busyTime: busyTime,
      idleTime: idleTime,
      totalTime: totalTime,
    );
  }
}
