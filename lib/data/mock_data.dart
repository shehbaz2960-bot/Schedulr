import '../models/process_model.dart';

class MockData {
  static const List<ProcessModel> processes = [
    ProcessModel(id: 'P1', name: 'Database Worker', burstTime: 8, arrivalTime: 0, priority: 1, status: ProcessStatus.running),
    ProcessModel(id: 'P2', name: 'Web Browser Engine', burstTime: 5, arrivalTime: 1, priority: 2, status: ProcessStatus.ready),
    ProcessModel(id: 'P3', name: 'Music Player', burstTime: 3, arrivalTime: 2, priority: 3, status: ProcessStatus.waiting),
    ProcessModel(id: 'P4', name: 'File Manager', burstTime: 6, arrivalTime: 3, priority: 2, status: ProcessStatus.ready),
    ProcessModel(id: 'P5', name: 'System Update', burstTime: 4, arrivalTime: 4, priority: 4, status: ProcessStatus.waiting),
  ];
}
