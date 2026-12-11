import 'package:flutter/material.dart';

import '../data/scheduler.dart';
import '../data/simulation_snapshot.dart';
import '../models/process_model.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_button.dart';
import '../widgets/top_bar.dart';

class SimulateScreen extends StatefulWidget {
  final List<ProcessModel> processes;
  final ValueChanged<SchedulingResult?> onResultChanged;
  final SchedulingResult? result;
  final SimulationSnapshot snapshot;
  final ValueChanged<int> onTimeChanged;
  final VoidCallback onToggleTheme;
  final bool isDark;

  const SimulateScreen({
    super.key,
    required this.processes,
    required this.onResultChanged,
    required this.result,
    required this.snapshot,
    required this.onTimeChanged,
    required this.onToggleTheme,
    required this.isDark,
  });

  @override
  State<SimulateScreen> createState() => _SimulateScreenState();
}

class _SimulateScreenState extends State<SimulateScreen> {
  SchedulingAlgorithm algorithm = SchedulingAlgorithm.fcfs;
  int quantum = 2;
  SchedulingResult? get result => widget.result;

  String get algorithmLabel {
    switch (algorithm) {
      case SchedulingAlgorithm.fcfs:
        return 'First Come First Serve';
      case SchedulingAlgorithm.sjf:
        return 'Shortest Job First';
      case SchedulingAlgorithm.priority:
        return 'Priority Scheduling';
      case SchedulingAlgorithm.roundRobin:
        return 'Round Robin';
    }
  }

  String get algorithmShortLabel {
    switch (algorithm) {
      case SchedulingAlgorithm.fcfs:
        return 'FCFS';
      case SchedulingAlgorithm.sjf:
        return 'SJF';
      case SchedulingAlgorithm.priority:
        return 'Priority';
      case SchedulingAlgorithm.roundRobin:
        return 'Round Robin';
    }
  }

  String get algorithmDescription {
    switch (algorithm) {
      case SchedulingAlgorithm.fcfs:
        return 'Non-preemptive: processes run in arrival order. Ties use list order.';
      case SchedulingAlgorithm.sjf:
        return 'Non-preemptive: the shortest available CPU burst runs first.';
      case SchedulingAlgorithm.priority:
        return 'Non-preemptive: the lowest priority number runs first.';
      case SchedulingAlgorithm.roundRobin:
        return 'Preemptive: processes share CPU time using a fixed time quantum.';
    }
  }

  void _runSimulation() {
    if (widget.processes.isEmpty) return;

    try {
      final calculated = Scheduler.run(
        widget.processes,
        algorithm,
        quantum: quantum,
      );
      widget.onResultChanged(calculated);
    } on ArgumentError catch (error) {
      widget.onResultChanged(null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message.toString())),
      );
    }
  }

  void _changeAlgorithm(SchedulingAlgorithm newAlgorithm) {
    setState(() => algorithm = newAlgorithm);
    if (result != null) _runSimulation();
  }

  void _changeQuantum(double value) {
    setState(() => quantum = value.round());
    if (result != null && algorithm == SchedulingAlgorithm.roundRobin) {
      _runSimulation();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TopBar(
                  title: 'Simulation',
                  subtitle: 'Compare CPU scheduling algorithms',
                  icon: Icons.play_circle_fill_rounded,
                  actions: [
                    IconButton.filledTonal(
                      tooltip: widget.isDark ? 'Use light theme' : 'Use dark theme',
                      onPressed: widget.onToggleTheme,
                      icon: Icon(
                        widget.isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 760;
                      final selector = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: const Icon(
                                  Icons.tune_rounded,
                                  color: AppTheme.primary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Scheduling algorithm',
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      algorithmDescription,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<SchedulingAlgorithm>(
                            initialValue: algorithm,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.account_tree_outlined),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: SchedulingAlgorithm.fcfs,
                                child: Text('FCFS · First Come First Serve'),
                              ),
                              DropdownMenuItem(
                                value: SchedulingAlgorithm.sjf,
                                child: Text('SJF · Shortest Job First'),
                              ),
                              DropdownMenuItem(
                                value: SchedulingAlgorithm.priority,
                                child: Text('Priority Scheduling'),
                              ),
                              DropdownMenuItem(
                                value: SchedulingAlgorithm.roundRobin,
                                child: Text('Round Robin'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value != null) _changeAlgorithm(value);
                            },
                          ),
                          if (algorithm == SchedulingAlgorithm.roundRobin) ...[
                            const SizedBox(height: 15),
                            Row(
                              children: [
                                Text(
                                  'Time quantum',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primary.withValues(alpha: 0.09),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$quantum ms',
                                    style: const TextStyle(
                                      color: AppTheme.primary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Slider(
                              value: quantum.toDouble(),
                              min: 1,
                              max: 6,
                              divisions: 5,
                              label: '$quantum ms',
                              onChanged: _changeQuantum,
                            ),
                          ],
                        ],
                      );

                      final runPanel = Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.055),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppTheme.primary.withValues(alpha: 0.10),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.dataset_outlined,
                                  color: AppTheme.primary,
                                  size: 19,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${widget.processes.length} processes loaded',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Text(
                              widget.processes.isEmpty
                                  ? 'Add at least one process before running a simulation.'
                                  : 'Run $algorithmShortLabel against the current process queue.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 16),
                            GradientButton(
                              text: 'Run Simulation',
                              icon: Icons.play_arrow_rounded,
                              onPressed:
                                  widget.processes.isEmpty ? null : _runSimulation,
                            ),
                          ],
                        ),
                      );

                      if (!wide) {
                        return Column(
                          children: [
                            selector,
                            const SizedBox(height: 16),
                            runPanel,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: selector),
                          const SizedBox(width: 18),
                          Expanded(flex: 2, child: runPanel),
                        ],
                      );
                    },
                  ),
                ),
                if (result == null) ...[
                  const SizedBox(height: 20),
                  _EmptySimulation(processCount: widget.processes.length),
                ] else ...[
                  const SizedBox(height: 20),
                  _SimulationClock(snapshot: widget.snapshot, onTimeChanged: widget.onTimeChanged),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Full schedule results · $algorithmLabel',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.09),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          algorithmShortLabel,
                          style: const TextStyle(
                            color: AppTheme.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 900 ? 4 : 2;
                      final gap = 12.0;
                      final width =
                          (constraints.maxWidth - gap * (columns - 1)) / columns;

                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          _ResultMetric(
                            width: width,
                            title: 'Avg. waiting',
                            value: '${result!.averageWaiting.toStringAsFixed(2)} ms',
                            icon: Icons.hourglass_bottom_rounded,
                            color: AppTheme.primary,
                          ),
                          _ResultMetric(
                            width: width,
                            title: 'Avg. turnaround',
                            value: '${result!.averageTurnaround.toStringAsFixed(2)} ms',
                            icon: Icons.speed_rounded,
                            color: AppTheme.info,
                          ),
                          _ResultMetric(
                            width: width,
                            title: 'CPU utilization',
                            value: '${result!.cpuUtilization.toStringAsFixed(1)}%',
                            icon: Icons.memory_rounded,
                            color: AppTheme.success,
                            progress: result!.cpuUtilization / 100,
                          ),
                          _ResultMetric(
                            width: width,
                            title: 'Idle / total time',
                            value: '${result!.idleTime} / ${result!.totalTime} ms',
                            icon: Icons.timelapse_rounded,
                            color: AppTheme.warning,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 26),
                  Text(
                    'Execution timeline',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'The Gantt chart shows CPU activity from time 0 to completion.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _GanttCard(result: result!),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Process metrics',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${result!.metrics.length} processes',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        horizontalMargin: 12,
                        columnSpacing: 34,
                        columns: const [
                          DataColumn(label: Text('Process')),
                          DataColumn(label: Text('Completion')),
                          DataColumn(label: Text('Turnaround')),
                          DataColumn(label: Text('Waiting')),
                        ],
                        rows: result!.metrics.map((metric) {
                          return DataRow(
                            cells: [
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: _colorFor(metric.process.id),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(metric.process.id),
                                  ],
                                ),
                              ),
                              DataCell(Text('${metric.completion} ms')),
                              DataCell(Text('${metric.turnaround} ms')),
                              DataCell(Text('${metric.waiting} ms')),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _colorFor(String id) {
    final colors = <Color>[
      AppTheme.primary,
      const Color(0xFF0EA5E9),
      const Color(0xFFF97316),
      const Color(0xFFEC4899),
      const Color(0xFF6366F1),
      const Color(0xFF22C55E),
    ];

    final match = RegExp(r'\d+').firstMatch(id);
    final number = int.tryParse(match?.group(0) ?? '') ?? 1;
    return colors[((number - 1) % colors.length + colors.length) % colors.length];
  }
}

class _ResultMetric extends StatelessWidget {
  final double width;
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final double? progress;

  const _ResultMetric({
    required this.width,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      width: width,
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 19),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            if (progress != null) ...[
              const SizedBox(height: 11),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: progress!.clamp(0.0, 1.0).toDouble(),
                  minHeight: 5,
                  backgroundColor: color.withValues(alpha: 0.09),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GanttCard extends StatelessWidget {
  final SchedulingResult result;

  const _GanttCard({required this.result});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (result.segments.isEmpty) {
      return const GlassCard(child: Text('No scheduling timeline available.'));
    }

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: result.segments.map((segment) {
                final duration = segment.end - segment.start;
                final width = (duration * 38.0).clamp(100.0, 220.0).toDouble();
                final idle = segment.processId == Scheduler.idleProcessId;
                final color = idle
                    ? theme.colorScheme.onSurfaceVariant
                    : _segmentColor(segment.processId);

                return Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: width,
                        height: 62,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: idle ? 0.06 : 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: color.withValues(alpha: idle ? 0.26 : 0.55),
                          ),
                        ),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                idle ? Icons.pause_rounded : Icons.memory_rounded,
                                size: 16,
                                color: color,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                segment.processId,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      SizedBox(
                        width: width,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${segment.start}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              '${segment.end} ms',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                _LegendDot(
                  color: theme.colorScheme.onSurfaceVariant,
                  label: 'Idle',
                ),
                const SizedBox(width: 16),
                Text(
                  'Busy ${result.busyTime} ms',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  'Total ${result.totalTime} ms',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _segmentColor(String id) {
    final colors = <Color>[
      AppTheme.primary,
      const Color(0xFF0EA5E9),
      const Color(0xFFF97316),
      const Color(0xFFEC4899),
      const Color(0xFF6366F1),
      const Color(0xFF22C55E),
    ];
    final match = RegExp(r'\d+').firstMatch(id);
    final number = int.tryParse(match?.group(0) ?? '') ?? 1;
    return colors[((number - 1) % colors.length + colors.length) % colors.length];
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _EmptySimulation extends StatelessWidget {
  final int processCount;

  const _EmptySimulation({required this.processCount});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Icon(
                Icons.timeline_rounded,
                color: AppTheme.primary,
                size: 28,
              ),
            ),
            const SizedBox(height: 13),
            Text(
              processCount == 0 ? 'No processes to simulate' : 'Ready to simulate',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              processCount == 0
                  ? 'Add a process from the Processes screen first.'
                  : 'Choose an algorithm and run it to generate performance metrics and a Gantt chart.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Manual clock for Phase 2. Playback and progressive Gantt rendering follow
/// in Phase 3; the existing full schedule remains visible below this card.
class _SimulationClock extends StatelessWidget {
  final SimulationSnapshot snapshot;
  final ValueChanged<int> onTimeChanged;

  const _SimulationClock({required this.snapshot, required this.onTimeChanged});

  @override
  Widget build(BuildContext context) {
    final time = snapshot.time;
    final total = snapshot.totalTime;
    final ready = snapshot.processes.where((p) => p.status == ProcessStatus.ready);
    final completed = snapshot.processes.where((p) => p.status == ProcessStatus.completed);
    final readyIds = ready.map((p) => p.id).join(', ');
    final completedIds = completed.map((p) => p.id).join(', ');
    final running = snapshot.runningId;
    final cpu = snapshot.isFinished ? 'Finished' : (running ?? 'Idle');
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Simulation clock', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('Time: $time / $total ms · CPU: $cpu'),
          const SizedBox(height: 8),
          if (total > 0)
            Slider(
              value: time.toDouble(),
              max: total.toDouble(),
              divisions: total <= 200 ? total : null,
              label: '$time ms',
              onChanged: (value) => onTimeChanged(value.round()),
              semanticFormatterCallback: (value) => '${value.round()} milliseconds',
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(onPressed: time > 0 ? () => onTimeChanged(0) : null, child: const Text('Reset clock')),
              OutlinedButton(onPressed: time > 0 ? () => onTimeChanged(time - 1) : null, child: const Text('Previous ms')),
              FilledButton.tonal(onPressed: time < total ? () => onTimeChanged(time + 1) : null, child: const Text('Next ms')),
              OutlinedButton(onPressed: time < total ? () => onTimeChanged(total) : null, child: const Text('Finish')),
            ],
          ),
          const SizedBox(height: 12),
          Text('Ready processes (${ready.length}): ${readyIds.isEmpty ? '—' : readyIds}'),
          Text('Completed processes (${completed.length}): ${completedIds.isEmpty ? '—' : completedIds}'),
          const SizedBox(height: 6),
          Text('View Processes for remaining burst and completion times at this clock position. Ready IDs are shown in process-list order, not dispatch order. I/O blocking is not modeled.', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
