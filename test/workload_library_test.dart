import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/cloud/workload_library.dart';
import 'package:schedulr/data/scheduler.dart';
import 'package:schedulr/models/process_model.dart';

void main() {
  test('Saved workload copies drop database IDs and regenerate labels', () {
    final inputs = libraryInputs([
      {
        'database_id': '99',
        'name': 'Worker',
        'arrival_time': 3,
        'burst_time': 5,
        'priority': 2,
      },
      {
        'database_id': '100',
        'name': 'Browser',
        'arrival_time': 0,
        'burst_time': 2,
        'priority': 1,
      },
    ]);
    expect(inputs.map((p) => p.id), ['P1', 'P2']);
    expect(inputs.every((p) => p.databaseId == null), isTrue);
    expect(inputs.first.burstTime, 5);
  });
  test('History payload keeps input order, metrics and idle segments', () {
    const input = [
      ProcessModel(
        id: 'P1',
        name: 'Late',
        arrivalTime: 5,
        burstTime: 2,
        priority: 1,
      ),
      ProcessModel(
        id: 'P2',
        name: 'Early',
        arrivalTime: 1,
        burstTime: 2,
        priority: 2,
      ),
    ];
    final result = Scheduler.run(input, SchedulingAlgorithm.fcfs);
    final payload = simulationHistoryPayload(
      input,
      SchedulingAlgorithm.fcfs,
      2,
      result,
    );
    expect(payload['p_algorithm'], 'fcfs');
    expect(payload['p_run']['total_time'], 7);
    expect(payload['p_run']['idle_time'], 3);
    expect(payload['p_segments'][0]['input_position'], isNull);
    expect(payload['p_segments'][1]['input_position'], 2);
    expect(payload['p_metrics'].length, 2);
  });
}
