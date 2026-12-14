import 'dart:async';

import 'package:flutter/material.dart';

import '../cloud/monitoring.dart';
import '../cloud/monitor_history.dart';
import '../widgets/monitor_charts.dart';
import '../widgets/top_bar.dart';
import '../models/process_model.dart';
import 'device_pairing_screen.dart';
import 'task_monitor_screen.dart';

class MonitorScreen extends StatefulWidget {
  final MonitoringRepository repository;
  final VoidCallback onToggleTheme;
  final bool isDark;
  final ValueChanged<ProcessModel>? onImport;
  const MonitorScreen({
    super.key,
    required this.repository,
    required this.onToggleTheme,
    required this.isDark,
    this.onImport,
  });

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  Timer? _timer;
  final _history = MonitorHistory();
  MonitorDevice? _device;
  bool _busy = false;
  bool _loaded = false;
  bool _error = false;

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
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    try {
      final device = await widget.repository.load().timeout(
        const Duration(seconds: 10),
      );
      if (!mounted) return;
      setState(() {
        if (device == null ||
            !device.connected ||
            device.snapshot == null ||
            _device?.pairedAt != device.pairedAt ||
            _device?.name != device.name) {
          _history.clear();
        }
        if (device != null && device.isOnline(DateTime.now())) {
          _history.add(
            MonitorSample.fromSnapshot(device.lastSeen!, device.snapshot!),
          );
        }
        _device = device;
        _loaded = true;
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPairing() async {
    if (_busy) return;
    final current = _device;
    if (current != null && current.connected) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace paired Windows computer?'),
          content: Text(
            'Your account supports one Windows computer. Pairing a new computer will replace ${current.name} and invalidate its current agent credential.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (!mounted || replace != true) return;
    }

    _timer?.cancel();
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DevicePairingScreen(repository: widget.repository),
      ),
    );
    if (!mounted) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
    await _refresh();
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disconnect Windows computer?'),
        content: const Text(
          'This revokes the monitoring credential and clears the latest readings. You must pair the agent again to resume monitoring.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) {
      return;
    }
    if (_busy) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A refresh is in progress. Please try again.'),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.repository.disconnect();
      if (!mounted) return;
      setState(() {
        _device = null;
        _history.clear();
        _error = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Device disconnected. Pair again to resume.'),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not confirm disconnection. Refresh and retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  num? _number(dynamic value) =>
      value is num && value.isFinite && value >= 0 ? value : null;
  String _percent(dynamic value) {
    final n = _number(value);
    return n == null || n > 100 ? 'Unavailable' : '${n.toStringAsFixed(1)}%';
  }

  String _bytes(
    dynamic value, {
    double divisor = 1073741824,
    String unit = 'GiB',
  }) {
    final n = _number(value);
    return n == null
        ? 'Unavailable'
        : '${(n / divisor).toStringAsFixed(2)} $unit';
  }

  String _count(dynamic value) =>
      _number(value)?.toInt().toString() ?? 'Unavailable';
  String _uptime(dynamic value) {
    final n = _number(value);
    if (n == null) return 'Unavailable';
    final seconds = n.toInt();
    return '${seconds ~/ 86400}d ${(seconds ~/ 3600) % 24}h ${(seconds ~/ 60) % 60}m';
  }

  Widget _panel(Widget child) => Card(
    margin: EdgeInsets.zero,
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );

  Widget _metric(
    String label,
    String value,
    IconData icon, {
    String? detail,
    dynamic percent,
  }) {
    final n = _number(percent);
    final scheme = Theme.of(context).colorScheme;
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: scheme.primary),
          const SizedBox(height: 8),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          if (n != null && n <= 100) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: n / 100, semanticsLabel: label),
          ],
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(detail, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Widget _grid(List<Widget> children, {double minWidth = 210}) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = ((constraints.maxWidth + 12) / (minWidth + 12))
          .floor()
          .clamp(1, 3)
          .toInt();
      final width = (constraints.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );

  Widget _processes(String title, dynamic raw) {
    final rows = raw is List ? raw.whereType<Map>().take(10).toList() : <Map>[];
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'Accessible processes only · CPU share of total logical CPU capacity',
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No process readings available.'),
            ),
          for (final row in rows) ...[
            const Divider(),
            Text(
              row['name']?.toString() ?? 'Unknown process',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                Text('PID ${_count(row['pid'])}'),
                Text('CPU ${_percent(row['cpu_percent'])}'),
                Text(
                  'RAM ${_bytes(row['memory_bytes'], divisor: 1048576, unit: 'MiB')}',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final device = _device;
    final snapshot = device?.connected == true ? device?.snapshot : null;
    final online = !_error && (device?.isOnline(DateTime.now()) ?? false);
    final status = _error
        ? 'Connection error'
        : !_loaded
        ? 'Connecting…'
        : device == null
        ? 'Not paired'
        : !device.connected
        ? 'Disconnected'
        : device.lastSeen == null
        ? 'Waiting for agent'
        : online
        ? 'Online'
        : 'Offline / stale';
    final scheme = Theme.of(context).colorScheme;
    final cores = snapshot?['logical_cpu_percent'];
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TopBar(
            title: 'System Monitor',
            subtitle: 'Real Windows telemetry · read-only',
            icon: Icons.monitor_heart_outlined,
            actions: [
              IconButton(
                tooltip: 'Refresh monitoring data',
                onPressed: _busy ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Toggle theme',
                onPressed: widget.onToggleTheme,
                icon: Icon(
                  widget.isDark
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: const Icon(Icons.track_changes),
              label: const Text('Task Monitor'),
              onPressed: () async {
                _timer?.cancel();
                final process = await Navigator.of(context).push<ProcessModel>(
                  MaterialPageRoute(
                    builder: (_) => TaskMonitorScreen(
                      repository: widget.repository,
                      allowImport: widget.onImport != null,
                    ),
                  ),
                );
                if (!mounted) return;
                _timer = Timer.periodic(
                  const Duration(seconds: 5),
                  (_) => _refresh(),
                );
                if (process != null) widget.onImport?.call(process);
                if (mounted) await _refresh();
              },
            ),
          ),
          const SizedBox(height: 20),
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(Icons.computer, color: scheme.primary),
                    Text(
                      device?.name ?? 'Windows computer',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Chip(
                      avatar: Icon(
                        online
                            ? Icons.check_circle_outline
                            : Icons.info_outline,
                        size: 18,
                        color: online ? Colors.green : scheme.onSurfaceVariant,
                      ),
                      label: Text(status),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  device?.lastSeen == null
                      ? 'No telemetry received yet.'
                      : 'Last received: ${device!.lastSeen!.toLocal().toString().split('.').first} (local time)',
                ),
                const SizedBox(height: 4),
                Text(
                  _error
                      ? 'Unable to refresh. Any readings below are last known values.'
                      : online
                      ? 'Automatically refreshes every 5 seconds while open.'
                      : 'Start the paired Windows agent to receive fresh readings.',
                ),
                if (device != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _openPairing,
                        icon: const Icon(Icons.add_link_rounded),
                        label: Text(
                          online
                              ? 'Replace Windows PC'
                              : 'Reconnect Windows PC',
                        ),
                      ),
                      if (device.connected)
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _disconnect,
                          icon: const Icon(Icons.link_off),
                          label: const Text('Disconnect device'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!_loaded && !_error)
            const Center(child: CircularProgressIndicator()),
          if (_error)
            _panel(
              const Text(
                'Could not read monitoring data. Check internet access, sign-in and the monitoring database migration. Refresh to retry.',
              ),
            ),
          if (_loaded && snapshot == null && !_error)
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device == null
                        ? 'Connect your Windows computer'
                        : 'Waiting for Windows telemetry',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    device == null
                        ? 'Generate a one-time pairing code in Schedulr, then enter it in the Windows agent. No mock readings are displayed.'
                        : 'Your computer is paired. Start the Windows monitoring agent to begin sending live readings.',
                  ),
                  if (device == null) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _openPairing,
                        icon: const Icon(Icons.add_link_rounded),
                        label: const Text('Connect Windows PC'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (snapshot != null) ...[
            if (!online)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Last known readings — not live',
                  style: TextStyle(
                    color: scheme.error,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            _grid([
              _metric(
                'CPU utilization',
                _percent(snapshot['cpu_percent']),
                Icons.memory,
                percent: snapshot['cpu_percent'],
                detail: '${_count(snapshot['logical_cpu_count'])} logical CPUs',
              ),
              _metric(
                'RAM utilization',
                _percent(snapshot['memory_percent']),
                Icons.storage,
                percent: snapshot['memory_percent'],
                detail:
                    '${_bytes(snapshot['memory_used_bytes'])} / ${_bytes(snapshot['memory_total_bytes'])}',
              ),
              _metric(
                'System drive ${snapshot['disk_path'] ?? ''}',
                _percent(snapshot['disk_percent']),
                Icons.sd_storage_outlined,
                percent: snapshot['disk_percent'],
                detail:
                    '${_bytes(snapshot['disk_used_bytes'])} / ${_bytes(snapshot['disk_total_bytes'])}',
              ),
              _metric(
                'Upload',
                _bytes(
                  snapshot['network_upload_bytes_per_sec'],
                  divisor: 1024,
                  unit: 'KiB/s',
                ),
                Icons.upload,
              ),
              _metric(
                'Download',
                _bytes(
                  snapshot['network_download_bytes_per_sec'],
                  divisor: 1024,
                  unit: 'KiB/s',
                ),
                Icons.download,
              ),
              _metric(
                'Running processes',
                _count(snapshot['process_count']),
                Icons.list_alt,
                detail: 'System uptime: ${_uptime(snapshot['uptime_seconds'])}',
              ),
            ]),
            const SizedBox(height: 12),
            MonitorCharts(samples: _history.samples, online: online),
            const SizedBox(height: 12),
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Logical CPU utilization',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  if (cores is! List || cores.isEmpty)
                    const Text('Unavailable')
                  else
                    for (var i = 0; i < cores.length && i < 1024; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            SizedBox(width: 68, child: Text('CPU $i')),
                            Expanded(
                              child: LinearProgressIndicator(
                                value:
                                    (_number(cores[i]) ?? 0).clamp(0, 100) /
                                    100,
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 85,
                              child: Text(
                                _percent(cores[i]),
                                textAlign: TextAlign.end,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _grid([
              _processes('Top CPU processes', snapshot['top_cpu']),
              _processes('Top memory processes', snapshot['top_memory']),
            ], minWidth: 340),
            const SizedBox(height: 12),
            const Text(
              'Windows measurements are separate from simulated scheduling metrics. Only the latest snapshot is stored in the cloud.',
            ),
          ],
        ],
      ),
    );
  }
}
