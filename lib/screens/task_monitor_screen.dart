import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../cloud/monitoring.dart';
import '../cloud/task_monitor.dart';
import '../data/scheduler.dart';
import '../models/process_model.dart';

class TaskMonitorScreen extends StatefulWidget {
  final MonitoringRepository repository;
  final bool allowImport;
  const TaskMonitorScreen({
    super.key,
    required this.repository,
    this.allowImport = false,
  });

  @override
  State<TaskMonitorScreen> createState() => _TaskMonitorScreenState();
}

class _TaskMonitorScreenState extends State<TaskMonitorScreen> {
  late final TaskRepository _repository = TaskRepository(widget.repository);
  Timer? _timer;
  MonitorDevice? _device;
  List<MonitoredTask> _tasks = [];
  final Map<String, List<_Point>> _history = {};
  bool _loading = true, _busy = false, _writing = false, _error = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy || _writing || !mounted) return;
    setState(() => _busy = true);
    try {
      final device = await widget.repository.load().timeout(
        const Duration(seconds: 10),
      );
      final tasks = await _repository.load().timeout(
        const Duration(seconds: 10),
      );
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        if (_device?.pairedAt != device?.pairedAt) _history.clear();
        _device = device;
        _tasks = tasks;
        _error = false;
        _history.removeWhere((id, _) => !tasks.any((task) => task.id == id));
        for (final task in tasks) {
          final reading = task.reading(device, now);
          final stamp = device?.lastSeen;
          if (reading == null ||
              stamp == null ||
              stamp.isBefore(task.createdAt)) {
            continue;
          }
          final points = _history.putIfAbsent(task.id, () => []);
          if (points.isEmpty || stamp.isAfter(points.last.time)) {
            points.add(
              _Point(
                stamp,
                reading.cpu,
                reading.memory == null ? null : reading.memory! / 1048576,
              ),
            );
            points.removeWhere(
              (p) =>
                  p.time.isBefore(stamp.subtract(const Duration(minutes: 5))),
            );
            if (points.length > 90) points.removeRange(0, points.length - 90);
          }
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _loading = false;
        });
      }
    }
  }

  bool get _online => !_error && (_device?.isOnline(DateTime.now()) ?? false);
  bool get _catalogReady =>
      _online && _device?.snapshot?['process_catalog'] is List;

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _mutate(Future<void> Function() action) async {
    if (_writing || _busy) {
      _message('Refresh in progress. Try again.');
      return;
    }
    setState(() => _writing = true);
    try {
      await action().timeout(const Duration(seconds: 15));
      if (mounted) _message('Task updated');
    } catch (_) {
      if (mounted) {
        _message(
          'Could not confirm the task change. Refresh and check the device, process availability and 30-task limit.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _writing = false);
        await _refresh();
      }
    }
  }

  Future<void> _add() async {
    if (!_catalogReady || _writing) return;
    final result =
        await showDialog<
          ({
            String name,
            String type,
            String mode,
            RunningProcess? process,
            String executable,
          })
        >(
          context: context,
          builder: (_) =>
              _AddTaskDialog(processes: RunningProcess.catalog(_device)),
        );
    if (!mounted || result == null) return;
    await _mutate(
      () => result.mode == 'process'
          ? _repository.add(result.name, result.type, result.process!)
          : _repository.addApplication(
              result.name,
              result.type,
              result.executable,
              allowWait: result.mode == 'upcoming',
            ),
    );
  }

  Future<void> _change(MonitoredTask task, String action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          action == 'delete'
              ? 'Remove task?'
              : action == 'completed'
              ? 'Confirm task completed?'
              : 'Stop monitoring?',
        ),
        content: Text(
          action == 'delete'
              ? 'Remove this saved task from your account.'
              : action == 'completed'
              ? 'Only confirm if you know the activity has finished. Schedulr cannot verify download or application-specific completion.'
              : 'Stops tracking this task. It does not stop the Windows process.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _mutate(() => _repository.change(task.id, action));
  }

  Future<void> _import(MonitoredTask task) async {
    final process = await showDialog<ProcessModel>(
      context: context,
      builder: (_) => _ImportDialog(task: task),
    );
    if (!mounted || process == null) return;
    Navigator.pop(context, process);
  }

  String _value(double? value, String unit, [double divisor = 1]) =>
      value == null ? '—' : '${(value / divisor).toStringAsFixed(1)}$unit';
  String _elapsed(MonitoredTask t) {
    final seconds = math.max(
      0,
      (t.endedAt ?? DateTime.now()).difference(t.createdAt).inSeconds,
    );
    return '${seconds ~/ 3600}h ${(seconds ~/ 60) % 60}m ${seconds % 60}s';
  }

  Widget _card(MonitoredTask task) {
    final now = DateTime.now();
    final reading = task.reading(_device, now, error: _error);
    final status = task.status(_device, now, error: _error);
    final points = _history[task.id] ?? const <_Point>[];
    final cpu = points.map((p) => p.cpu).whereType<double>().toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(task.name, style: Theme.of(context).textTheme.titleLarge),
                Chip(label: Text(status)),
              ],
            ),
            Text(
              '${task.type} · ${task.processName} · ${task.isApplication ? 'Application (all matching processes)' : 'PID ${task.pid}'}',
            ),
            Text('Tracking elapsed: ${_elapsed(task)}'),
            const SizedBox(height: 8),
            if (reading != null) ...[
              if (task.isApplication) ...[
                Text(
                  '${reading.memberCount} observable matching processes · combined readings',
                ),
                if (reading.partial)
                  const Text(
                    'Partial readings: some metrics or catalog entries are unavailable.',
                  ),
              ],
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  Text('CPU ${_value(reading.cpu, '%')}'),
                  Text('RAM ${_value(reading.memory, ' MiB', 1048576)}'),
                  Text('I/O read ${_value(reading.read, ' KiB/s', 1024)}'),
                  Text('I/O write ${_value(reading.write, ' KiB/s', 1024)}'),
                ],
              ),
              Text(
                'Last received: ${_device!.lastSeen!.toLocal().toString().split('.').first}',
              ),
            ] else
              Text(
                task.isApplication
                    ? 'No live application reading available. Monitoring resumes when a matching process is observable.'
                    : 'No live process reading available.',
              ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Performance trends'),
              children: [
                if (points.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text(
                      'No samples collected while this screen is open.',
                    ),
                  )
                else ...[
                  Text(
                    'Last five minutes · ${points.length} samples · ${reading == null ? 'not live' : 'live'}',
                  ),
                  if (cpu.isNotEmpty)
                    Text(
                      'Sample average CPU: ${(cpu.reduce((a, b) => a + b) / cpu.length).toStringAsFixed(1)}% · Peak: ${cpu.reduce((a, b) => math.max(a, b)).toStringAsFixed(1)}%',
                    ),
                  _Trend(
                    title: 'CPU %',
                    points: List.of(points),
                    maximum: 100,
                    memory: false,
                  ),
                  _Trend(
                    title: 'RAM MiB',
                    points: List.of(points),
                    maximum: points.fold<double>(
                      1.0,
                      (m, p) => math.max(m, p.ram ?? 0.0),
                    ),
                    memory: true,
                  ),
                ],
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (task.state == 'active') ...[
                  OutlinedButton(
                    onPressed: _writing ? null : () => _change(task, 'stopped'),
                    child: const Text('Stop monitoring'),
                  ),
                  OutlinedButton(
                    onPressed: _writing
                        ? null
                        : () => _change(task, 'completed'),
                    child: const Text('Mark complete'),
                  ),
                ],
                if (widget.allowImport)
                  OutlinedButton.icon(
                    onPressed: _writing ? null : () => _import(task),
                    icon: const Icon(Icons.input),
                    label: const Text('Import into simulator'),
                  ),
                TextButton(
                  onPressed: _writing ? null : () => _change(task, 'delete'),
                  child: const Text('Remove'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Task Monitor'),
        actions: [
          IconButton(
            onPressed: _busy || _writing ? null : _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Track Windows applications and processes',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Text(
              'Create named activities and watch their actual resource use. This is read-only monitoring, not task execution or exact download progress.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _catalogReady && !_writing && !_busy ? _add : null,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Task'),
                ),
                Text('${_tasks.length} / 30 saved tasks'),
                if (_catalogReady)
                  Text(
                    '${RunningProcess.catalog(_device).length} observable processes',
                  ),
              ],
            ),
            if (_loading || _writing) const LinearProgressIndicator(),
            if (_error)
              const Text(
                'Could not load tasks. Check connection and migrations 004 and 005, then refresh.',
              ),
            if (!_catalogReady && !_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'To add a task, start the updated paired Windows agent with --share-process-list. Wait for a fresh process list.',
                ),
              ),
            if (_device?.snapshot?['catalog_truncated'] == true)
              const Text(
                'Process list limited to 1,024 entries. Unlisted processes may be inaccessible or outside the limit.',
              ),
            if (!_loading && !_error && _tasks.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No monitored tasks. Add an application, a specific process or an upcoming executable.',
                  ),
                ),
              ),
            for (final task in _tasks) _card(task),
            const SizedBox(height: 12),
            const Text(
              'CPU percentage is normalized across logical CPUs. I/O is process read/write activity, not per-download network throughput. Graph history and peak/average values use only samples collected in this screen. Application totals combine observable processes with the same executable name, including future launches. Shared RAM may be counted more than once; protected processes or different executable names may be missing. Marking complete is manual.',
            ),
          ],
        ),
      ),
    );
  }
}

class _AddTaskDialog extends StatefulWidget {
  final List<RunningProcess> processes;
  const _AddTaskDialog({required this.processes});
  @override
  State<_AddTaskDialog> createState() => _AddTaskDialogState();
}

class _AddTaskDialogState extends State<_AddTaskDialog> {
  final _name = TextEditingController(),
      _executable = TextEditingController(),
      _search = TextEditingController();
  String _query = '', _type = 'Custom', _mode = 'application';
  RunningProcess? _selected;
  @override
  void dispose() {
    _name.dispose();
    _executable.dispose();
    _search.dispose();
    super.dispose();
  }

  bool get _validExecutable {
    final exe = _executable.text.trim();
    return exe.length > 4 &&
        exe.length <= 160 &&
        exe.toLowerCase().endsWith('.exe') &&
        !exe.contains('/') &&
        !exe.contains(String.fromCharCode(92)) &&
        !exe.codeUnits.any((c) => c < 32 || c == 127);
  }

  @override
  Widget build(BuildContext context) {
    final source = _mode == 'application'
        ? RunningProcess.applications(widget.processes)
        : widget.processes;
    final candidates =
        source
            .where(
              (p) =>
                  p.name.toLowerCase().contains(_query.toLowerCase()) ||
                  (_mode == 'process' && p.pid.toString().contains(_query)),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    final canSave =
        _name.text.trim().isNotEmpty &&
        _name.text.trim().length <= 80 &&
        (_mode == 'upcoming' ? _validExecutable : _selected != null);
    return AlertDialog(
      scrollable: true,
      title: const Text('Add monitoring task'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Task name',
                hintText: 'e.g. Browser activity',
              ),
            ),
            DropdownButton<String>(
              isExpanded: true,
              value: _type,
              items: taskTypes
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _type = value);
              },
            ),
            const SizedBox(height: 8),
            const Text('Monitoring mode'),
            DropdownButton<String>(
              isExpanded: true,
              value: _mode,
              items: const [
                DropdownMenuItem(
                  value: 'application',
                  child: Text('Application (recommended)'),
                ),
                DropdownMenuItem(
                  value: 'process',
                  child: Text('Individual process (PID)'),
                ),
                DropdownMenuItem(
                  value: 'upcoming',
                  child: Text('Upcoming application'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _mode = value;
                  _selected = null;
                  _query = '';
                  _search.clear();
                });
              },
            ),
            if (_mode == 'upcoming') ...[
              const Text(
                'Enter an executable name, not a file path. Monitoring begins when it appears and follows future launches.',
              ),
              TextField(
                controller: _executable,
                maxLength: 160,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Executable name',
                  hintText: 'e.g. firefox.exe',
                ),
              ),
            ] else ...[
              Text(
                _mode == 'application'
                    ? 'Combines all observable processes with the same executable name, including new instances.'
                    : 'Tracks only the selected PID and creation time.',
              ),
              TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value.trim()),
                decoration: InputDecoration(
                  labelText: _mode == 'application'
                      ? 'Search application'
                      : 'Search process name or PID',
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 8),
              if (_selected != null)
                Text(
                  'Selected: ${_selected!.name}${_mode == 'process' ? ' · PID ${_selected!.pid}' : ' · ${_selected!.memberCount} processes'}',
                ),
              SizedBox(
                height: 200,
                child: candidates.isEmpty
                    ? const Center(
                        child: Text('No matching accessible processes'),
                      )
                    : ListView.builder(
                        itemCount: candidates.length,
                        itemBuilder: (context, i) {
                          final p = candidates[i];
                          final selected =
                              _selected != null &&
                              (_mode == 'application'
                                  ? _selected!.name == p.name
                                  : _selected!.pid == p.pid &&
                                        _selected!.startedMs == p.startedMs);
                          return ListTile(
                            dense: true,
                            selected: selected,
                            leading: Icon(
                              selected
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                            ),
                            title: Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${_mode == 'application' ? '${p.memberCount} processes' : 'PID ${p.pid}'} · CPU ${p.cpu?.toStringAsFixed(1) ?? '—'}%',
                            ),
                            onTap: () => setState(() => _selected = p),
                          );
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: canSave
              ? () => Navigator.pop(context, (
                  name: _name.text.trim(),
                  type: _type,
                  mode: _mode,
                  process: _selected,
                  executable: _mode == 'upcoming'
                      ? _executable.text.trim()
                      : _selected!.name,
                ))
              : null,
          child: const Text('Start monitoring'),
        ),
      ],
    );
  }
}

class _ImportDialog extends StatefulWidget {
  final MonitoredTask task;
  const _ImportDialog({required this.task});
  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _form = GlobalKey<FormState>();
  final _arrival = TextEditingController(),
      _burst = TextEditingController(),
      _priority = TextEditingController();
  @override
  void dispose() {
    _arrival.dispose();
    _burst.dispose();
    _priority.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController c, String label, int min, int max) =>
      TextFormField(
        controller: c,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        validator: (v) {
          final n = int.tryParse(v ?? '');
          return n == null || n < min || n > max ? 'Enter $min–$max' : null;
        },
      );
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Import into simulator'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.task.name),
          const Text(
            'Only the task name is imported. Enter hypothetical scheduling parameters; these are not measured Windows scheduling values.',
          ),
          _field(_arrival, 'Arrival time (ms)', 0, Scheduler.maxInputValue),
          _field(_burst, 'Burst time (ms)', 1, Scheduler.maxTotalBurst),
          _field(
            _priority,
            'Priority (1 = highest)',
            1,
            Scheduler.maxInputValue,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            ProcessModel(
              id: '',
              name: widget.task.name,
              arrivalTime: int.parse(_arrival.text),
              burstTime: int.parse(_burst.text),
              priority: int.parse(_priority.text),
            ),
          );
        },
        child: const Text('Add to workload'),
      ),
    ],
  );
}

class _Point {
  final DateTime time;
  final double? cpu, ram;
  const _Point(this.time, this.cpu, this.ram);
}

class _Trend extends StatelessWidget {
  final String title;
  final List<_Point> points;
  final double maximum;
  final bool memory;
  const _Trend({
    required this.title,
    required this.points,
    required this.maximum,
    required this.memory,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$title · 0–${maximum.toStringAsFixed(0)}'),
        Semantics(
          label: '$title trend over five minutes',
          child: SizedBox(
            height: 80,
            width: double.infinity,
            child: CustomPaint(
              painter: _TrendPainter(
                points,
                maximum,
                memory,
                Theme.of(context).colorScheme.primary,
                Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _TrendPainter extends CustomPainter {
  final List<_Point> points;
  final double maximum;
  final bool memory;
  final Color color, grid;
  _TrendPainter(this.points, this.maximum, this.memory, this.color, this.grid);
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (points.isEmpty) return;
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final end = points.last.time;
    Offset? previous;
    DateTime? last;
    for (final p in points) {
      final value = memory ? p.ram : p.cpu;
      if (value == null) {
        previous = null;
        last = null;
        continue;
      }
      final x =
          size.width *
          (1 - end.difference(p.time).inMilliseconds / 300000).clamp(0.0, 1.0);
      final y = size.height * (1 - (value / maximum).clamp(0.0, 1.0));
      final next = Offset(x.toDouble(), y.toDouble());
      if (previous != null &&
          last != null &&
          p.time.difference(last).inSeconds <= 15) {
        canvas.drawLine(previous, next, line);
      }
      canvas.drawCircle(next, 2, line);
      previous = next;
      last = p.time;
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) => true;
}
