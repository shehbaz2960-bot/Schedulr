enum ProcessStatus { notArrived, running, ready, waiting, completed }

class ProcessModel {
  final String id;
  final String? databaseId;
  final String name;
  final int burstTime;
  final int arrivalTime;
  final int priority;
  final ProcessStatus status;
  // Runtime fields are populated by SimulationSnapshot, not the input form.
  final int? remainingTime;
  final int? completionTime;

  const ProcessModel({
    required this.id,
    this.databaseId,
    required this.name,
    required this.burstTime,
    required this.arrivalTime,
    required this.priority,
    this.status = ProcessStatus.ready,
    this.remainingTime,
    this.completionTime,
  });

  String get statusText {
    switch (status) {
      case ProcessStatus.notArrived:
        return 'NOT ARRIVED';
      case ProcessStatus.running:
        return 'RUNNING';
      case ProcessStatus.ready:
        return 'READY';
      case ProcessStatus.waiting:
        return 'WAITING';
      case ProcessStatus.completed:
        return 'COMPLETED';
    }
  }
}
