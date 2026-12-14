import 'dart:async';

import 'package:flutter/material.dart';

import '../data/ready_queue.dart';
import '../data/scheduler.dart';
import '../data/simulation_snapshot.dart';
import '../models/process_model.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_button.dart';
import '../widgets/interactive_gantt.dart';
import '../widgets/top_bar.dart';

class SimulateScreen extends StatefulWidget {
  final List<ProcessModel> processes;
  final ValueChanged<SchedulingResult?> onResultChanged;
  final Future<void> Function(SchedulingAlgorithm, int, SchedulingResult)?
  onSaveResult;
  final SchedulingResult? result;
  final SimulationSnapshot snapshot;
  final ValueChanged<int> onTimeChanged;
  final VoidCallback onToggleTheme;
  final bool isDark;
  final bool isActive;

  const SimulateScreen({
    super.key,
    required this.processes,
    required this.onResultChanged,
    this.onSaveResult,
    required this.result,
    required this.snapshot,
    required this.onTimeChanged,
    required this.onToggleTheme,
    required this.isDark,
    this.isActive = true,
  });

  @override
  State<SimulateScreen> createState() => _SimulateScreenState();
}

class _SimulateScreenState extends State<SimulateScreen> {
  SchedulingAlgorithm algorithm = SchedulingAlgorithm.fcfs;
  int quantum = 2;
  SchedulingResult? get result => widget.result;
  Timer? _timer;
  bool _savingResult = false;
  double _speed = 1;
  bool get _playing => _timer != null;

  void _cancelPlayback() {
    _timer?.cancel();
    _timer = null;
  }

  void _pause() {
    if (_playing) setState(_cancelPlayback);
  }

  void _seek(int time) {
    _pause();
    widget.onTimeChanged(time);
  }

  void _startPlayback() {
    final schedule = result;
    if (schedule == null || schedule.totalTime == 0 || !widget.isActive) return;
    _cancelPlayback();
    var next = widget.snapshot.time;
    if (next >= schedule.totalTime) {
      next = 0;
      widget.onTimeChanged(0);
    }
    setState(() {
      _timer = Timer.periodic(Duration(milliseconds: (500 / _speed).round()), (
        timer,
      ) {
        if (!mounted || !widget.isActive || !identical(result, schedule)) {
          timer.cancel();
          if (mounted) _pause();
          return;
        }
        next++;
        widget.onTimeChanged(next);
        if (next >= schedule.totalTime) _pause();
      });
    });
  }

  void _changeSpeed(double speed) {
    final wasPlaying = _playing;
    setState(() => _speed = speed);
    if (wasPlaying) _startPlayback();
  }

  @override
  void didUpdateWidget(covariant SimulateScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isActive || !identical(oldWidget.result, result)) {
      _cancelPlayback();
    }
  }

  @override
  void dispose() {
    _cancelPlayback();
    super.dispose();
  }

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
      case SchedulingAlgorithm.srtf:
        return 'Shortest Remaining Time First';
      case SchedulingAlgorithm.preemptivePriority:
        return 'Preemptive Priority';
      case SchedulingAlgorithm.multilevelQueue:
        return 'Multilevel Queue';
      case SchedulingAlgorithm.multilevelFeedbackQueue:
        return 'Multilevel Feedback Queue';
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
      case SchedulingAlgorithm.srtf:
        return 'SRTF';
      case SchedulingAlgorithm.preemptivePriority:
        return 'P-Priority';
      case SchedulingAlgorithm.multilevelQueue:
        return 'MLQ';
      case SchedulingAlgorithm.multilevelFeedbackQueue:
        return 'MLFQ';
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
      case SchedulingAlgorithm.srtf:
        return 'Preemptive: the process with the shortest remaining CPU burst runs. Ties use arrival and list order.';
      case SchedulingAlgorithm.preemptivePriority:
        return 'Preemptive: a lower priority number can interrupt the running process. Ties use arrival and list order.';
      case SchedulingAlgorithm.multilevelQueue:
        return 'Fixed queues: priorities 1–2 use Round Robin; priorities 3+ use FCFS. High queue preempts low queue.';
      case SchedulingAlgorithm.multilevelFeedbackQueue:
        return 'All jobs start in Q0 (2 ms RR), then demote to Q1 (4 ms RR), then Q2 (FCFS). Higher queues preempt lower queues; no aging or boosts.';
    }
  }

  void _runSimulation() {
    if (widget.processes.isEmpty) return;
    _pause();

    try {
      final calculated = Scheduler.run(
        widget.processes,
        algorithm,
        quantum: quantum,
      );
      widget.onResultChanged(calculated);
    } on ArgumentError catch (error) {
      widget.onResultChanged(null);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message.toString())));
    }
  }

  Future<void> _saveResult() async {
    final schedule = result;
    if (schedule == null ||
        schedule.totalTime == 0 ||
        _savingResult ||
        widget.onSaveResult == null) {
      return;
    }
    setState(() => _savingResult = true);
    try {
      await widget.onSaveResult!(algorithm, quantum, schedule);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Simulation saved to history')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save simulation. Check connection and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingResult = false);
    }
  }

  void _changeAlgorithm(SchedulingAlgorithm newAlgorithm) {
    setState(() => algorithm = newAlgorithm);
    if (result != null) _runSimulation();
  }

  void _changeQuantum(double value) {
    setState(() => quantum = value.round());
    if (result != null &&
        (algorithm == SchedulingAlgorithm.roundRobin ||
            algorithm == SchedulingAlgorithm.multilevelQueue)) {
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
                      tooltip: widget.isDark
                          ? 'Use light theme'
                          : 'Use dark theme',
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
                                  color: AppTheme.primary.withValues(
                                    alpha: 0.10,
                                  ),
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
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      algorithmDescription,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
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
                              DropdownMenuItem(
                                value: SchedulingAlgorithm.srtf,
                                child: Text(
                                  'SRTF · Shortest Remaining Time',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              DropdownMenuItem(
                                value: SchedulingAlgorithm.preemptivePriority,
                                child: Text(
                                  'Preemptive Priority',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              DropdownMenuItem(
                                value: SchedulingAlgorithm.multilevelQueue,
                                child: Text(
                                  'MLQ · Multilevel Queue',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              DropdownMenuItem(
                                value:
                                    SchedulingAlgorithm.multilevelFeedbackQueue,
                                child: Text(
                                  'MLFQ · Multilevel Feedback Queue',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            onChanged: (value) {
                              if (value != null) _changeAlgorithm(value);
                            },
                          ),
                          if (algorithm == SchedulingAlgorithm.roundRobin ||
                              algorithm ==
                                  SchedulingAlgorithm.multilevelQueue) ...[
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
                                    color: AppTheme.primary.withValues(
                                      alpha: 0.09,
                                    ),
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
                              onPressed: widget.processes.isEmpty
                                  ? null
                                  : _runSimulation,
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
                  if (widget.onSaveResult != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _savingResult ? null : _saveResult,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(
                        _savingResult ? 'Saving result…' : 'Save result',
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  _SimulationClock(
                    snapshot: widget.snapshot,
                    readyIds: readyQueue(widget.snapshot, result!, algorithm),
                    playing: _playing,
                    speed: _speed,
                    onPlay: _startPlayback,
                    onPause: _pause,
                    onSpeedChanged: _changeSpeed,
                    onTimeChanged: _seek,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Execution timeline',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Watch the CPU timeline grow. Select a block for details.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  InteractiveGantt(
                    key: ObjectKey(result!),
                    result: result!,
                    time: widget.snapshot.time,
                    onInspect: _pause,
                  ),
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
                          (constraints.maxWidth - gap * (columns - 1)) /
                          columns;

                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          _ResultMetric(
                            width: width,
                            title: 'Avg. waiting',
                            value:
                                '${result!.averageWaiting.toStringAsFixed(2)} ms',
                            icon: Icons.hourglass_bottom_rounded,
                            color: AppTheme.primary,
                          ),
                          _ResultMetric(
                            width: width,
                            title: 'Avg. turnaround',
                            value:
                                '${result!.averageTurnaround.toStringAsFixed(2)} ms',
                            icon: Icons.speed_rounded,
                            color: AppTheme.info,
                          ),
                          _ResultMetric(
                            width: width,
                            title: 'CPU utilization',
                            value:
                                '${result!.cpuUtilization.toStringAsFixed(1)}%',
                            icon: Icons.memory_rounded,
                            color: AppTheme.success,
                            progress: result!.cpuUtilization / 100,
                          ),
                          _ResultMetric(
                            width: width,
                            title: 'Idle / total time',
                            value:
                                '${result!.idleTime} / ${result!.totalTime} ms',
                            icon: Icons.timelapse_rounded,
                            color: AppTheme.warning,
                          ),
                        ],
                      );
                    },
                  ),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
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

  Color _colorFor(String id) => processTimelineColor(id);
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
              processCount == 0
                  ? 'No processes to simulate'
                  : 'Ready to simulate',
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

/// Playback controls use the shared clock; the scheduler remains immutable.
class _SimulationClock extends StatelessWidget {
  final SimulationSnapshot snapshot;
  final List<String> readyIds;
  final bool playing;
  final double speed;
  final VoidCallback onPlay;
  final VoidCallback onPause;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<int> onTimeChanged;

  const _SimulationClock({
    required this.snapshot,
    required this.readyIds,
    required this.playing,
    required this.speed,
    required this.onPlay,
    required this.onPause,
    required this.onSpeedChanged,
    required this.onTimeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final time = snapshot.time;
    final total = snapshot.totalTime;
    final completed = snapshot.processes.where(
      (p) => p.status == ProcessStatus.completed,
    );
    final completedIds = completed.map((p) => p.id).join(', ');
    ProcessModel? running;
    for (final process in snapshot.processes) {
      if (process.status == ProcessStatus.running) {
        running = process;
        break;
      }
    }
    final cpu = snapshot.isFinished ? 'Finished' : (running?.id ?? 'Idle');
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Simulation clock', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Time: $time / $total ms · CPU: $cpu',
            key: const ValueKey('simulation-clock'),
          ),
          if (running != null)
            Text(
              '${running.name} · Remaining burst: ${running.remainingTime} ms',
            ),
          const SizedBox(height: 8),
          if (total > 0)
            Slider(
              value: time.toDouble(),
              max: total.toDouble(),
              divisions: total <= 200 ? total : null,
              label: '$time ms',
              onChanged: (value) => onTimeChanged(value.round()),
              semanticFormatterCallback: (value) =>
                  '${value.round()} milliseconds',
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('playback-toggle'),
                onPressed: total == 0 ? null : (playing ? onPause : onPlay),
                icon: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(
                  playing
                      ? 'Pause'
                      : (time == 0
                            ? 'Play'
                            : (time == total ? 'Replay' : 'Resume')),
                ),
              ),
              OutlinedButton(
                onPressed: time > 0 || playing ? () => onTimeChanged(0) : null,
                child: const Text('Reset clock'),
              ),
              OutlinedButton(
                onPressed: time > 0 ? () => onTimeChanged(time - 1) : null,
                child: const Text('Previous ms'),
              ),
              FilledButton.tonal(
                onPressed: time < total ? () => onTimeChanged(time + 1) : null,
                child: const Text('Next ms'),
              ),
              OutlinedButton(
                onPressed: time < total ? () => onTimeChanged(total) : null,
                child: const Text('Finish'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Playback speed', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final rate in <double>[0.5, 1, 2, 4])
                ChoiceChip(
                  label: Text('${rate == 0.5 ? '0.5' : rate.toInt()}×'),
                  selected: speed == rate,
                  onSelected: (_) => onSpeedChanged(rate),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Ready queue (${readyIds.length}): ${readyIds.isEmpty ? '—' : readyIds.join(' → ')}',
          ),
          Text(
            'Completed processes (${completed.length}): ${completedIds.isEmpty ? '—' : completedIds}',
          ),
          const SizedBox(height: 6),
          Text(
            '1× advances 1 simulated ms every 500 real ms. The ready queue shows current dispatch order; future arrivals may change dispatch order. I/O blocking is not modeled.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
