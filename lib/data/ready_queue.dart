import '../models/process_model.dart';
import 'scheduler.dart';
import 'simulation_snapshot.dart';

/// Ordering of processes eligible at this clock instant. The running process
/// is excluded. Round Robin's next dispatch order is recovered from the
/// immutable schedule (new arrivals join behind already queued jobs).
List<String> readyQueue(
  SimulationSnapshot snapshot,
  SchedulingResult result,
  SchedulingAlgorithm algorithm,
) {
  final ready = snapshot.processes
      .where((process) => process.status == ProcessStatus.ready)
      .toList();
  final order = <String, int>{
    for (var i = 0; i < snapshot.processes.length; i++)
      snapshot.processes[i].id: i,
  };
  final nextDispatch = <String, int>{};
  if (algorithm == SchedulingAlgorithm.roundRobin) {
    for (final segment in result.segments) {
      if (segment.start >= snapshot.time) {
        nextDispatch.putIfAbsent(segment.processId, () => segment.start);
      }
    }
  }
  ready.sort((a, b) {
    final comparison = switch (algorithm) {
      SchedulingAlgorithm.fcfs => 0,
      SchedulingAlgorithm.sjf => a.burstTime.compareTo(b.burstTime),
      SchedulingAlgorithm.priority => a.priority.compareTo(b.priority),
      SchedulingAlgorithm.roundRobin =>
        (nextDispatch[a.id] ?? result.totalTime)
            .compareTo(nextDispatch[b.id] ?? result.totalTime),
    };
    if (comparison != 0) return comparison;
    final arrival = a.arrivalTime.compareTo(b.arrivalTime);
    return arrival != 0 ? arrival : order[a.id]!.compareTo(order[b.id]!);
  });
  return ready.map((process) => process.id).toList();
}
