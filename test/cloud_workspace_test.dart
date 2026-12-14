import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/cloud/workspace.dart';
import 'package:schedulr/models/process_model.dart';

void main() {
  test('Cloud workspace distinguishes absent and empty saved lists', () {
    expect(
      CloudWorkspace.fromJson({'revision': null, 'processes': []}).revision,
      isNull,
    );
    final saved = CloudWorkspace.fromJson({'revision': 1, 'processes': []});
    expect(saved.revision, 1);
    expect(saved.processes, isEmpty);
  });
  test('Cloud mapping preserves database IDs and derives visible labels', () {
    final state = CloudWorkspace.fromJson({
      'revision': 4,
      'processes': [
        {
          'database_id': '123456789012345678',
          'name': 'Worker',
          'arrival_time': 3,
          'burst_time': 7,
          'priority': 2,
        },
      ],
    });
    expect(state.processes.single.id, 'P1');
    expect(state.processes.single.databaseId, '123456789012345678');
    expect(CloudWorkspace.encode(state.processes).single, {
      'database_id': '123456789012345678',
      'name': 'Worker',
      'arrival_time': 3,
      'burst_time': 7,
      'priority': 2,
    });
  });
  test('New processes do not send a fabricated database identity', () {
    const p = ProcessModel(
      id: 'P1',
      name: 'New',
      arrivalTime: 0,
      burstTime: 1,
      priority: 1,
    );
    expect(CloudWorkspace.encode([p]).single['database_id'], isNull);
  });
}
