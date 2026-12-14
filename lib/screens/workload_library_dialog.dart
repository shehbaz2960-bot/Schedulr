import 'package:flutter/material.dart';

import '../cloud/workload_library.dart';
import '../data/algorithm_comparison.dart';
import '../data/scheduler.dart';
import '../models/process_model.dart';

class WorkloadLibraryDialog extends StatefulWidget {
  final WorkloadLibraryRepository repository;
  final List<ProcessModel> current;
  final bool history;
  const WorkloadLibraryDialog({
    super.key,
    required this.repository,
    required this.current,
    required this.history,
  });

  @override
  State<WorkloadLibraryDialog> createState() => _WorkloadLibraryDialogState();
}

class _WorkloadLibraryDialogState extends State<WorkloadLibraryDialog> {
  final _name = TextEditingController();
  late Future<List<Map<String, dynamic>>> _rows;
  bool _busy = false;
  String? _error;
  Future<List<Map<String, dynamic>>> _fetch() => widget.history
      ? widget.repository.history()
      : widget.repository.workloads();

  @override
  void initState() {
    super.initState();
    _rows = _fetch();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Action failed. Check your connection and use a unique workload name when saving.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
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
      ) ??
      false;

  Future<void> _load(int id) async {
    if (!await _confirm(
          'Replace current workspace?',
          'The saved inputs will replace the active process list and automatically sync. Save a named copy of your current workload first if you need it.',
        ) ||
        !mounted) {
      return;
    }
    await _perform(() async {
      final inputs = await widget.repository.loadInputs(
        id,
        history: widget.history,
      );
      if (mounted) Navigator.pop(context, inputs);
    });
  }

  Future<void> _delete(int id) async {
    if (!await _confirm(
          'Delete saved item?',
          'This removes the saved item from your account, not the active workspace.',
        ) ||
        !mounted) {
      return;
    }
    await _perform(() async {
      await widget.repository.delete(id, history: widget.history);
      if (mounted) setState(() => _rows = _fetch());
    });
  }

  String _algorithm(String value) {
    for (final algorithm in SchedulingAlgorithm.values) {
      if (algorithm.name == value) return algorithm.comparisonLabel;
    }
    return value;
  }

  String _date(dynamic value) =>
      (DateTime.tryParse(value.toString())
          ?.toLocal()
          .toString()
          .split('.')
          .first ??
      'Unknown date');
  String _number(dynamic value) =>
      value is num ? value.toStringAsFixed(2) : '—';

  Widget _entry(Map<String, dynamic> row) {
    final id = (row['id'] as num).toInt();
    final runs = row['simulation_runs'];
    final run = runs is List && runs.isNotEmpty
        ? Map<String, dynamic>.from(runs.first as Map)
        : <String, dynamic>{};
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.history
                  ? _algorithm(run['algorithm']?.toString() ?? 'Simulation')
                  : row['name'].toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(_date(row[widget.history ? 'created_at' : 'updated_at'])),
            if (widget.history) ...[
              const SizedBox(height: 8),
              Text(
                'Total: ${run['total_time'] ?? '—'} ms · Quantum: ${row['quantum']} ms',
              ),
              Text(
                'Waiting: ${_number(run['average_waiting'])} ms · Turnaround: ${_number(run['average_turnaround'])} ms',
              ),
              Text(
                'Response: ${_number(run['average_response'])} ms · CPU: ${_number(run['cpu_utilization'])}%',
              ),
              Text(
                'Throughput: ${_number(run['throughput'])} jobs/ms · Switches: ${run['context_switches'] ?? '—'}',
              ),
            ],
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: _busy ? null : () => _load(id),
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Load inputs'),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : () => _delete(id),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.history ? 'Simulation history' : 'Saved workloads'),
    content: SizedBox(
      width: 600,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.history) ...[
              const Text(
                'Save a reusable copy of your current processes. Your active workspace is saved separately.',
              ),
              TextField(
                controller: _name,
                maxLength: 120,
                enabled: !_busy,
                decoration: const InputDecoration(labelText: 'Workload name'),
              ),
              FilledButton.icon(
                onPressed: _busy || widget.current.isEmpty
                    ? null
                    : () => _perform(() async {
                        final name = _name.text.trim();
                        if (name.isEmpty || name == 'Current workspace') {
                          setState(
                            () => _error = 'Enter a different, non-empty name.',
                          );
                          return;
                        }
                        await widget.repository.saveWorkload(
                          name,
                          widget.current,
                        );
                        if (mounted) {
                          setState(() {
                            _name.clear();
                            _rows = _fetch();
                          });
                        }
                      }),
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save current workload'),
              ),
              if (widget.current.isEmpty)
                const Text('Add processes first to save a workload.'),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _rows,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Column(
                    children: [
                      const Text('Could not load saved data.'),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _rows = _fetch()),
                        child: const Text('Retry'),
                      ),
                    ],
                  );
                }
                final rows = snapshot.data ?? [];
                if (rows.isEmpty) {
                  return Text(
                    widget.history
                        ? 'No saved simulations yet. Run a simulation and select Save result.'
                        : 'No saved workloads yet.',
                  );
                }
                return Column(children: [for (final row in rows) _entry(row)]);
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}
