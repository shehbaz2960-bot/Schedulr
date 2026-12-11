enum ProcessStatus { running, ready, waiting, completed }

class ProcessModel {
  final String id;
  final String name;
  final int burstTime;
  final int arrivalTime;
  final int priority;
  final ProcessStatus status;

  const ProcessModel({
    required this.id,
    required this.name,
    required this.burstTime,
    required this.arrivalTime,
    required this.priority,
    this.status = ProcessStatus.ready,
  });

  String get statusText {
    switch (status) {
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
