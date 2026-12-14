import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/algorithm_comparison.dart';
import '../data/scheduler.dart';
import '../models/process_model.dart';
import 'workspace.dart';

/// Copies inputs, never the workspace's persistent database identifiers.
List<ProcessModel> libraryInputs(List<dynamic> rows) => [
  for (var i = 0; i < rows.length; i++)
    ProcessModel(
      id: 'P${i + 1}',
      name: rows[i]['name'] as String,
      arrivalTime: (rows[i]['arrival_time'] as num).toInt(),
      burstTime: (rows[i]['burst_time'] as num).toInt(),
      priority: (rows[i]['priority'] as num).toInt(),
    ),
];

Map<String, dynamic> simulationHistoryPayload(
  List<ProcessModel> input,
  SchedulingAlgorithm algorithm,
  int quantum,
  SchedulingResult result,
) {
  final performance = AlgorithmPerformance.fromResult(algorithm, result);
  final positions = <String, int>{
    for (var i = 0; i < input.length; i++) input[i].id: i + 1,
  };
  return {
    'p_inputs': CloudWorkspace.encode(input),
    'p_algorithm': algorithm.name,
    'p_quantum': quantum,
    'p_run': {
      'busy_time': result.busyTime,
      'idle_time': result.idleTime,
      'total_time': result.totalTime,
      'average_waiting': result.averageWaiting,
      'average_turnaround': result.averageTurnaround,
      'average_response': performance.averageResponse,
      'cpu_utilization': result.cpuUtilization,
      'throughput': performance.throughput,
      'context_switches': performance.contextSwitches,
    },
    'p_metrics': [
      for (final metric in result.metrics)
        {
          'input_position': positions[metric.process.id]!,
          'completion_time': metric.completion,
          'turnaround_time': metric.turnaround,
          'waiting_time': metric.waiting,
          'response_time': performance.responseTimes[metric.process.id]!,
        },
    ],
    'p_segments': [
      for (final segment in result.segments)
        {
          'input_position': positions[segment.processId],
          'start_time': segment.start,
          'end_time': segment.end,
        },
    ],
  };
}

class WorkloadLibraryRepository {
  final SupabaseClient client;
  const WorkloadLibraryRepository(this.client);

  Future<List<Map<String, dynamic>>> workloads() async => await client
      .from('scenarios')
      .select('id,name,updated_at')
      .eq('kind', 'saved')
      .order('updated_at', ascending: false)
      .limit(100);

  Future<List<Map<String, dynamic>>> history() async => await client
      .from('simulation_batches')
      .select(
        'id,created_at,quantum,simulation_runs(algorithm,total_time,average_waiting,average_turnaround,average_response,cpu_utilization,throughput,context_switches)',
      )
      .eq('kind', 'simulation')
      .order('created_at', ascending: false)
      .limit(100);

  Future<void> saveWorkload(String name, List<ProcessModel> processes) async {
    await client.rpc(
      'save_named_workload',
      params: {'p_name': name, 'p_processes': CloudWorkspace.encode(processes)},
    );
  }

  Future<void> saveSimulation(
    List<ProcessModel> processes,
    SchedulingAlgorithm algorithm,
    int quantum,
    SchedulingResult result,
  ) async {
    await client.rpc(
      'save_simulation_history',
      params: simulationHistoryPayload(processes, algorithm, quantum, result),
    );
  }

  Future<List<ProcessModel>> loadInputs(int id, {required bool history}) async {
    final rows = history
        ? await client
              .from('simulation_inputs')
              .select('name,arrival_time,burst_time,priority')
              .eq('batch_id', id)
              .order('position')
        : await client
              .from('processes')
              .select('name,arrival_time,burst_time,priority')
              .eq('scenario_id', id)
              .order('sort_order');
    if (rows.isEmpty) {
      throw StateError('No saved processes found');
    }
    return libraryInputs(rows);
  }

  Future<void> delete(int id, {required bool history}) async {
    if (history) {
      await client
          .from('simulation_batches')
          .delete()
          .eq('id', id)
          .eq('kind', 'simulation');
    } else {
      await client.from('scenarios').delete().eq('id', id).eq('kind', 'saved');
    }
  }
}
