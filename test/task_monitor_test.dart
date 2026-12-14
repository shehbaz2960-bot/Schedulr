import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/cloud/monitoring.dart';
import 'package:schedulr/cloud/task_monitor.dart';

void main() {
  final now = DateTime.utc(2026, 12, 13, 12);
  final paired = now.subtract(const Duration(minutes: 10));
  final task = MonitoredTask(
    id: 't',
    name: 'Download',
    type: 'Download',
    processName: 'chrome.exe',
    state: 'active',
    pid: 123,
    startedMs: 5000,
    pairedAt: paired,
    createdAt: now,
  );
  MonitorDevice device({
    int started = 5000,
    bool present = true,
    bool pidPresent = true,
    bool complete = true,
    bool stale = false,
    bool replaced = false,
    bool sharing = true,
  }) => MonitorDevice(
    name: 'PC',
    connected: true,
    pairedAt: replaced ? now : paired,
    lastSeen: stale ? now.subtract(const Duration(seconds: 30)) : now,
    snapshot: {
      if (sharing)
        'process_catalog': [
          if (present)
            {
              'pid': 123,
              'started_ms': started,
              'name': 'chrome.exe',
              'cpu_percent': 5.5,
              'memory_bytes': 1048576,
            },
        ],
      'process_ids_complete': complete,
      'process_ids': [if (pidPresent) 123],
    },
  );
  test('live matching identity returns actual reading', () {
    expect(task.reading(device(), now)?.cpu, 5.5);
    expect(task.status(device(), now), 'Process running');
  });
  test('PID reuse never follows a different process', () {
    expect(task.reading(device(started: 6000), now), isNull);
    expect(
      task.status(device(started: 6000), now),
      'Process stopped / PID reused',
    );
  });
  test('unobservable and stopped are distinct', () {
    expect(task.status(device(present: false), now), 'Process not observable');
    expect(
      task.status(
        device(present: false, pidPresent: false, complete: false),
        now,
      ),
      'Process not observable',
    );
    expect(
      task.status(device(present: false, pidPresent: false), now),
      'Process stopped',
    );
  });
  test('stale, changed pairing and opt-out never show live data', () {
    expect(task.reading(device(stale: true), now), isNull);
    expect(task.reading(device(replaced: true), now), isNull);
    expect(task.reading(device(sharing: false), now), isNull);
    expect(
      task.status(device(sharing: false), now),
      'Process sharing disabled',
    );
    expect(task.status(device(), now, error: true), 'Connection error');
  });

  final app = MonitoredTask(
    id: 'app',
    name: 'Browser',
    type: 'Custom',
    processName: 'chrome.exe',
    state: 'active',
    pid: null,
    startedMs: null,
    pairedAt: paired,
    createdAt: now,
    mode: 'application',
  );
  MonitorDevice groupDevice(
    List<Map<String, dynamic>> processes, {
    bool stale = false,
  }) => MonitorDevice(
    name: 'PC',
    connected: true,
    pairedAt: paired,
    lastSeen: stale ? now.subtract(const Duration(seconds: 30)) : now,
    snapshot: {'process_catalog': processes},
  );
  Map<String, dynamic> row(int pid, String name, double? cpu, int ram) => {
    'pid': pid,
    'started_ms': 5000 + pid,
    'name': name,
    'cpu_percent': cpu,
    'memory_bytes': ram,
    'read_bytes_per_sec': 10,
    'write_bytes_per_sec': 20,
  };
  test('application combines matching executable names case-insensitively', () {
    final d = groupDevice([
      row(1, 'Chrome.exe', 0, 100),
      row(2, 'chrome.exe', 12.5, 200),
      row(3, 'other.exe', 50, 500),
    ]);
    final reading = app.reading(d, now)!;
    expect(reading.memberCount, 2);
    expect(reading.cpu, 12.5);
    expect(reading.memory, 300);
    expect(reading.read, 20);
    expect(reading.write, 40);
    expect(app.status(d, now), 'Application running');
  });
  test('upcoming and restarted applications follow new instances without PID binding', () {
    final empty = groupDevice([]);
    expect(app.reading(empty, now), isNull);
    expect(app.status(empty, now), 'Waiting / no matching observable process');
    expect(
      app.reading(groupDevice([row(42, 'chrome.exe', 8, 100)]), now)?.cpu,
      8,
    );
    expect(
      app.reading(groupDevice([row(77, 'chrome.exe', 3, 100)]), now)?.cpu,
      3,
    );
    expect(
      app.reading(
        groupDevice([row(77, 'chrome.exe', 3, 100)], stale: true),
        now,
      ),
      isNull,
    );
  });
  test('partial metrics are not fabricated as zeros', () {
    final d = groupDevice([
      row(1, 'chrome.exe', null, 100),
      row(2, 'chrome.exe', null, 200),
    ]);
    expect(app.reading(d, now)?.cpu, isNull);
    expect(app.reading(d, now)?.partial, isTrue);
    final mixed = groupDevice([
      row(1, 'chrome.exe', null, 100),
      row(2, 'chrome.exe', 3, 200),
    ]);
    expect(app.reading(mixed, now)?.cpu, 3);
    expect(app.reading(mixed, now)?.partial, isTrue);
  });
  test(
    'application rows deserialize nullable PID; old rows remain PID tasks',
    () {
      final base = <String, dynamic>{
        'id': 't',
        'task_name': 'Browser',
        'task_type': 'Custom',
        'process_name': 'chrome.exe',
        'state': 'active',
        'paired_at': paired.toIso8601String(),
        'created_at': now.toIso8601String(),
      };
      final grouped = MonitoredTask.fromJson({
        ...base,
        'monitoring_mode': 'application',
        'pid': null,
        'started_ms': null,
      });
      expect(grouped.isApplication, isTrue);
      expect(grouped.pid, isNull);
      final old = MonitoredTask.fromJson({
        ...base,
        'pid': 123,
        'started_ms': 5000,
      });
      expect(old.isApplication, isFalse);
      expect(old.pid, 123);
    },
  );
}
