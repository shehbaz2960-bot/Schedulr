import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/process_model.dart';

class CloudWorkspace {
  final int? revision;
  final List<ProcessModel> processes;

  const CloudWorkspace(this.revision, this.processes);

  factory CloudWorkspace.fromJson(Map<String, dynamic> data) {
    final rows = data['processes'] as List<dynamic>;
    return CloudWorkspace(
      (data['revision'] as num?)?.toInt(),
      List.generate(rows.length, (i) {
        final row = Map<String, dynamic>.from(rows[i] as Map);
        return ProcessModel(
          id: 'P${i + 1}',
          databaseId: row['database_id'].toString(),
          name: row['name'] as String,
          arrivalTime: (row['arrival_time'] as num).toInt(),
          burstTime: (row['burst_time'] as num).toInt(),
          priority: (row['priority'] as num).toInt(),
        );
      }),
    );
  }

  static List<Map<String, dynamic>> encode(List<ProcessModel> processes) => [
    for (final p in processes)
      {
        'database_id': p.databaseId,
        'name': p.name,
        'arrival_time': p.arrivalTime,
        'burst_time': p.burstTime,
        'priority': p.priority,
      },
  ];
}

class WorkspaceRepository {
  final SupabaseClient client;
  const WorkspaceRepository(this.client);

  Future<CloudWorkspace> load() async {
    final response = await client.rpc('load_workspace');
    return CloudWorkspace.fromJson(Map<String, dynamic>.from(response as Map));
  }

  Future<CloudWorkspace> save(
    List<ProcessModel> processes,
    int? revision,
  ) async {
    final response = await client.rpc(
      'save_workspace',
      params: {
        'p_processes': CloudWorkspace.encode(processes),
        'p_expected_revision': revision,
      },
    );
    return CloudWorkspace.fromJson(Map<String, dynamic>.from(response as Map));
  }
}
