import '../models/process_model.dart';
import 'scheduler.dart';

/// State at an integer simulation time. Segments use [start, end) intervals.
/// No wall-clock timing or I/O is modeled. The scheduler remains the source
/// of truth for the execution timeline.
class SimulationSnapshot {
  final int time;
  final int totalTime;
  final bool hasSchedule;
  final String? runningId;
  final List<ProcessModel> processes;

  const SimulationSnapshot._({
    required this.time,
    required this.totalTime,
    required this.hasSchedule,
    required this.runningId,
    required this.processes,
  });

  bool get isFinished => hasSchedule && time == totalTime;
  bool get isIdle => hasSchedule && !isFinished && runningId == null;

  factory SimulationSnapshot.at(
    List<ProcessModel> input,
    SchedulingResult? schedule,
    int requestedTime,
  ) {
    final total = schedule?.totalTime ?? 0;
    final time = requestedTime < 0
        ? 0
        : (requestedTime > total ? total : requestedTime);
    final executed = <String, int>{};
    final lastEnd = <String, int>{};
    String? runningId;

    for (final segment in schedule?.segments ?? const <GanttSegment>[]) {
      if (segment.start > time) break;
      if (segment.processId == Scheduler.idleProcessId) continue;
      final end = segment.end < time ? segment.end : time;
      if (end > segment.start) {
        executed.update(
          segment.processId,
          (value) => value + end - segment.start,
          ifAbsent: () => end - segment.start,
        );
        lastEnd[segment.processId] = end;
      }
      if (segment.start <= time && time < segment.end) {
        runningId = segment.processId;
      }
    }

    final views = input.map((process) {
      final remaining = process.burstTime - (executed[process.id] ?? 0);
      final status = process.arrivalTime > time
          ? ProcessStatus.notArrived
          : remaining == 0
          ? ProcessStatus.completed
          : runningId == process.id
          ? ProcessStatus.running
          : ProcessStatus.ready;
      return ProcessModel(
        id: process.id,
        databaseId: process.databaseId,
        name: process.name,
        burstTime: process.burstTime,
        arrivalTime: process.arrivalTime,
        priority: process.priority,
        status: status,
        remainingTime: remaining,
        completionTime: remaining == 0 ? lastEnd[process.id] : null,
      );
    });

    return SimulationSnapshot._(
      time: time,
      totalTime: total,
      hasSchedule: schedule != null,
      runningId: runningId,
      processes: List<ProcessModel>.unmodifiable(views),
    );
  }
}
