import '../models/process_model.dart';
import 'scheduler.dart';

extension ComparisonAlgorithmLabel on SchedulingAlgorithm {
  String get comparisonLabel => switch (this) {
    SchedulingAlgorithm.fcfs => 'FCFS',
    SchedulingAlgorithm.sjf => 'SJF',
    SchedulingAlgorithm.priority => 'Priority',
    SchedulingAlgorithm.roundRobin => 'Round Robin',
    SchedulingAlgorithm.srtf => 'SRTF',
    SchedulingAlgorithm.preemptivePriority => 'Preemptive Priority',
    SchedulingAlgorithm.multilevelQueue => 'MLQ',
    SchedulingAlgorithm.multilevelFeedbackQueue => 'MLFQ',
  };
}

enum ComparisonMetric {
  waiting('Avg waiting', 'ms', false),
  turnaround('Avg turnaround', 'ms', false),
  response('Avg response', 'ms', false),
  utilization('CPU utilization', '%', true),
  throughput('Throughput', 'jobs/ms', true),
  switches('Context switches', '', false);

  final String label;
  final String unit;
  final bool higherIsBetter;
  const ComparisonMetric(this.label, this.unit, this.higherIsBetter);

  String format(double value) => switch (this) {
    ComparisonMetric.switches => value.toStringAsFixed(0),
    ComparisonMetric.throughput => value.toStringAsFixed(4),
    _ => value.toStringAsFixed(2),
  };
}

class AlgorithmPerformance {
  final SchedulingAlgorithm algorithm;
  final SchedulingResult result;
  final Map<String, int> responseTimes;
  final double averageResponse;
  final double throughput;
  final int contextSwitches;

  const AlgorithmPerformance._({
    required this.algorithm,
    required this.result,
    required this.responseTimes,
    required this.averageResponse,
    required this.throughput,
    required this.contextSwitches,
  });

  factory AlgorithmPerformance.fromResult(
    SchedulingAlgorithm algorithm,
    SchedulingResult result,
  ) {
    final starts = <String, int>{};
    var switches = 0;
    String? previous;
    for (final segment in result.segments) {
      final id = segment.processId;
      if (id == Scheduler.idleProcessId) {
        previous = null;
        continue;
      }
      starts.putIfAbsent(id, () => segment.start);
      if (previous != null && previous != id) switches++;
      previous = id;
    }
    final response = <String, int>{
      for (final metric in result.metrics)
        metric.process.id:
            starts[metric.process.id]! - metric.process.arrivalTime,
    };
    return AlgorithmPerformance._(
      algorithm: algorithm,
      result: result,
      responseTimes: Map.unmodifiable(response),
      averageResponse: response.isEmpty
          ? 0
          : response.values.fold<int>(0, (sum, value) => sum + value) /
                response.length,
      throughput: result.totalTime == 0
          ? 0
          : result.metrics.length / result.totalTime,
      contextSwitches: switches,
    );
  }

  double value(ComparisonMetric metric) => switch (metric) {
    ComparisonMetric.waiting => result.averageWaiting,
    ComparisonMetric.turnaround => result.averageTurnaround,
    ComparisonMetric.response => averageResponse,
    ComparisonMetric.utilization => result.cpuUtilization,
    ComparisonMetric.throughput => throughput,
    ComparisonMetric.switches => contextSwitches.toDouble(),
  };
}

class AlgorithmComparison {
  final List<AlgorithmPerformance> performances;
  final int quantum;
  final int processCount;

  const AlgorithmComparison._(
    this.performances,
    this.quantum,
    this.processCount,
  );

  factory AlgorithmComparison.run(List<ProcessModel> input, {int quantum = 2}) {
    final workload = List<ProcessModel>.unmodifiable(input);
    final results = [
      for (final algorithm in SchedulingAlgorithm.values)
        AlgorithmPerformance.fromResult(
          algorithm,
          Scheduler.run(workload, algorithm, quantum: quantum),
        ),
    ];
    return AlgorithmComparison._(
      List.unmodifiable(results),
      quantum,
      workload.length,
    );
  }

  List<AlgorithmPerformance> bestFor(ComparisonMetric metric) {
    if (processCount == 0) return const [];
    final best = performances
        .map((p) => p.value(metric))
        .reduce(
          (a, b) => metric.higherIsBetter ? (a > b ? a : b) : (a < b ? a : b),
        );
    return performances
        .where((p) => (p.value(metric) - best).abs() < 1e-9)
        .toList(growable: false);
  }
}
