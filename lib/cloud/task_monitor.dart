import 'monitoring.dart';

const taskTypes = [
  'Download',
  'Installation',
  'Rendering',
  'Compilation',
  'Gaming',
  'Virtualization',
  'Background service',
  'Custom',
];

class RunningProcess {
  final int pid, startedMs;
  final String name;
  final int memberCount;
  final bool partial;
  final double? cpu, memory, read, write;
  const RunningProcess(
    this.pid,
    this.startedMs,
    this.name, {
    this.cpu,
    this.memory,
    this.read,
    this.write,
    this.memberCount = 1,
    this.partial = false,
  });

  static double? metric(dynamic value) =>
      value is num && value.isFinite && value >= 0 ? value.toDouble() : null;

  static List<RunningProcess> catalog(MonitorDevice? device) {
    final raw = device?.snapshot?['process_catalog'];
    if (raw is! List) return [];
    return [
      for (final item in raw)
        if (item is Map &&
            item['pid'] is int &&
            item['started_ms'] is int &&
            item['name'] is String)
          RunningProcess(
            item['pid'] as int,
            item['started_ms'] as int,
            item['name'] as String,
            cpu: metric(item['cpu_percent']),
            memory: metric(item['memory_bytes']),
            read: metric(item['read_bytes_per_sec']),
            write: metric(item['write_bytes_per_sec']),
          ),
    ];
  }

  // Group by executable basename, not by PID or window title. Do not fabricate
  // zero readings for inaccessible or newly started members.
  static List<RunningProcess> applications(
    List<RunningProcess> processes, {
    bool truncated = false,
  }) {
    final groups = <String, List<RunningProcess>>{};
    for (final p in processes) {
      final name = p.name.trim().toLowerCase();
      if (name.isEmpty || name == '(unknown)') continue;
      groups.putIfAbsent(name, () => []).add(p);
    }
    return groups.entries.map((entry) {
      final members = entry.value;
      double? total(double? Function(RunningProcess) get) {
        final known = members.map(get).whereType<double>().toList();
        return known.isEmpty ? null : known.fold<double>(0, (a, b) => a + b);
      }

      final cpu = total((p) => p.cpu);
      return RunningProcess(
        0,
        0,
        entry.key,
        memberCount: members.length,
        partial:
            truncated ||
            members.any(
              (p) =>
                  p.cpu == null ||
                  p.memory == null ||
                  p.read == null ||
                  p.write == null,
            ),
        cpu: cpu?.clamp(0.0, 100.0).toDouble(),
        memory: total((p) => p.memory),
        read: total((p) => p.read),
        write: total((p) => p.write),
      );
    }).toList();
  }
}

class MonitoredTask {
  final String id, name, type, processName, state;
  final int? pid, startedMs;
  final String mode;
  bool get isApplication => mode == 'application';
  final DateTime pairedAt, createdAt;
  final DateTime? endedAt;
  const MonitoredTask({
    required this.id,
    required this.name,
    required this.type,
    required this.processName,
    required this.state,
    required this.pid,
    required this.startedMs,
    required this.pairedAt,
    required this.createdAt,
    this.endedAt,
    this.mode = 'process',
  });

  factory MonitoredTask.fromJson(Map<String, dynamic> row) => MonitoredTask(
    id: row['id'] as String,
    name: row['task_name'] as String,
    type: row['task_type'] as String,
    processName: row['process_name'] as String,
    state: row['state'] as String,
    pid: (row['pid'] as num?)?.toInt(),
    startedMs: (row['started_ms'] as num?)?.toInt(),
    mode: row['monitoring_mode'] as String? ?? 'process',
    pairedAt: DateTime.parse(row['paired_at'] as String),
    createdAt: DateTime.parse(row['created_at'] as String),
    endedAt: DateTime.tryParse(row['ended_at']?.toString() ?? ''),
  );

  RunningProcess? reading(
    MonitorDevice? device,
    DateTime now, {
    bool error = false,
  }) {
    if (state != 'active' ||
        error ||
        device == null ||
        !device.isOnline(now) ||
        device.pairedAt != pairedAt) {
      return null;
    }
    final catalog = RunningProcess.catalog(device);
    if (isApplication) {
      for (final group in RunningProcess.applications(
        catalog,
        truncated: device.snapshot?['catalog_truncated'] == true,
      )) {
        if (group.name == processName.toLowerCase()) return group;
      }
      return null;
    }
    for (final p in catalog) {
      if (p.pid == pid && p.startedMs == startedMs) return p;
    }
    return null;
  }

  String status(MonitorDevice? device, DateTime now, {bool error = false}) {
    if (state == 'completed') return 'Completed (user confirmed)';
    if (state == 'stopped') return 'Monitoring stopped';
    if (error) return 'Connection error';
    if (device == null || !device.connected) return 'Device disconnected';
    if (device.pairedAt != pairedAt) return 'Device pairing changed';
    if (!device.isOnline(now)) return 'Device offline / stale';
    final snapshot = device.snapshot!;
    if (snapshot['process_catalog'] is! List) return 'Process sharing disabled';
    final p = reading(device, now);
    if (p != null) {
      if ((p.cpu ?? 0) >= 80) return 'High CPU usage';
      return isApplication ? 'Application running' : 'Process running';
    }
    if (isApplication) return 'Waiting / no matching observable process';
    if (RunningProcess.catalog(device)
        .any((p) => p.pid == pid && p.startedMs != startedMs)) {
      return 'Process stopped / PID reused';
    }
    final ids = snapshot['process_ids'];
    if (snapshot['process_ids_complete'] == true &&
        ids is List &&
        !ids.contains(pid)) {
      return 'Process stopped';
    }
    return 'Process not observable';
  }
}

class TaskRepository {
  final MonitoringRepository monitor;
  const TaskRepository(this.monitor);
  Future<List<MonitoredTask>> load() async {
    final rows = await monitor.client
        .from('monitoring_tasks')
        .select()
        .eq('user_id', monitor.userId)
        .order('created_at', ascending: false);
    return rows.map(MonitoredTask.fromJson).toList();
  }

  Future<void> add(String name, String type, RunningProcess process) async {
    await monitor.client.rpc(
      'add_monitoring_task',
      params: {
        'p_task_name': name,
        'p_task_type': type,
        'p_pid': process.pid,
        'p_started_ms': process.startedMs,
      },
    );
  }

  Future<void> addApplication(
    String name,
    String type,
    String executable, {
    bool allowWait = false,
  }) async {
    await monitor.client.rpc(
      'add_application_monitoring_task',
      params: {
        'p_task_name': name,
        'p_task_type': type,
        'p_process_name': executable,
        'p_allow_wait': allowWait,
      },
    );
  }

  Future<void> change(String id, String action) async {
    await monitor.client.rpc(
      'change_monitoring_task',
      params: {'p_task_id': id, 'p_action': action},
    );
  }
}
