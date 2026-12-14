import 'package:flutter/material.dart';

import '../data/algorithm_comparison.dart';
import '../data/scheduler.dart';
import '../models/process_model.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_button.dart';
import '../widgets/interactive_gantt.dart';
import '../widgets/top_bar.dart';

class ComparisonScreen extends StatefulWidget {
  final List<ProcessModel> processes;
  final VoidCallback onToggleTheme;
  final bool isDark;

  const ComparisonScreen({
    super.key,
    required this.processes,
    required this.onToggleTheme,
    required this.isDark,
  });

  @override
  State<ComparisonScreen> createState() => _ComparisonScreenState();
}

class _ComparisonScreenState extends State<ComparisonScreen> {
  int _quantum = 2;
  AlgorithmComparison? _comparison;
  String? _error;
  ComparisonMetric _metric = ComparisonMetric.waiting;
  SchedulingAlgorithm _selected = SchedulingAlgorithm.fcfs;

  void _run() {
    try {
      final comparison = AlgorithmComparison.run(
        widget.processes,
        quantum: _quantum,
      );
      setState(() {
        _comparison = comparison;
        _error = null;
      });
    } on ArgumentError catch (error) {
      setState(() {
        _comparison = null;
        _error = '${error.message}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final comparison = _comparison;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TopBar(
                  title: 'Algorithm Comparison',
                  subtitle: 'One workload, eight scheduling policies',
                  icon: Icons.analytics_outlined,
                  actions: [
                    IconButton(
                      onPressed: widget.onToggleTheme,
                      tooltip: widget.isDark ? 'Light mode' : 'Dark mode',
                      icon: Icon(
                        widget.isDark
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Comparison setup',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${widget.processes.length} processes · 8 algorithms · identical input',
                      ),
                      const SizedBox(height: 12),
                      Text('RR / MLQ time quantum: $_quantum ms'),
                      Slider(
                        key: const ValueKey('comparison-quantum'),
                        value: _quantum.toDouble(),
                        min: 1,
                        max: 6,
                        divisions: 5,
                        label: '$_quantum ms',
                        onChanged: (value) => setState(() {
                          _quantum = value.round();
                          _comparison = null;
                          _error = null;
                        }),
                      ),
                      const Text(
                        'MLFQ uses fixed 2 ms / 4 ms / FCFS queues. Context-switch overhead is zero.',
                      ),
                      const SizedBox(height: 14),
                      GradientButton(
                        text: 'Compare all algorithms',
                        icon: Icons.compare_arrows_rounded,
                        onPressed: widget.processes.isEmpty ? null : _run,
                      ),
                      if (widget.processes.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            'Add processes in the Process Manager to compare algorithms.',
                          ),
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            _error!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                    ],
                  ),
                ),
                if (comparison != null) ...[
                  const SizedBox(height: 16),
                  _MetricTable(comparison: comparison),
                  const SizedBox(height: 16),
                  _MetricChart(
                    comparison: comparison,
                    metric: _metric,
                    onChanged: (metric) => setState(() => _metric = metric),
                  ),
                  const SizedBox(height: 16),
                  GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Schedule details',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Select an algorithm to inspect its complete execution timeline and per-process metrics.',
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final p in comparison.performances)
                              ChoiceChip(
                                key: ValueKey(
                                  'comparison-detail-${p.algorithm.name}',
                                ),
                                label: Text(p.algorithm.comparisonLabel),
                                selected: _selected == p.algorithm,
                                onSelected: (_) =>
                                    setState(() => _selected = p.algorithm),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _ScheduleDetail(
                          key: ValueKey(_selected),
                          performance: comparison.performances.firstWhere(
                            (p) => p.algorithm == _selected,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (widget.processes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const GlassCard(
                    child: Text(
                      'Run a comparison to see the metric table, performance charts and individual schedules.',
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
}

class _MetricTable extends StatelessWidget {
  final AlgorithmComparison comparison;
  const _MetricTable({required this.comparison});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final best = {
      for (final metric in ComparisonMetric.values)
        metric: comparison.bestFor(metric).map((p) => p.algorithm).toSet(),
    };
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Performance summary', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            'Best values are marked with a star; ties are included. Scroll sideways for all metrics.',
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                const DataColumn(label: Text('Algorithm')),
                for (final metric in ComparisonMetric.values)
                  DataColumn(
                    numeric: true,
                    label: Text(
                      '${metric.label}${metric.unit.isEmpty ? '' : ' (${metric.unit})'}',
                    ),
                  ),
              ],
              rows: [
                for (final p in comparison.performances)
                  DataRow(
                    cells: [
                      DataCell(Text(p.algorithm.comparisonLabel)),
                      for (final metric in ComparisonMetric.values)
                        DataCell(
                          Text(
                            '${metric.format(p.value(metric))}${best[metric]!.contains(p.algorithm) ? ' ★' : ''}',
                            style: best[metric]!.contains(p.algorithm)
                                ? TextStyle(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'No universal winner: lower waiting, turnaround, response and switch counts are preferred; higher utilization and throughput are preferred.',
          ),
        ],
      ),
    );
  }
}

class _MetricChart extends StatelessWidget {
  final AlgorithmComparison comparison;
  final ComparisonMetric metric;
  final ValueChanged<ComparisonMetric> onChanged;
  const _MetricChart({
    required this.comparison,
    required this.metric,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final best = comparison.bestFor(metric).map((p) => p.algorithm).toSet();
    final max = comparison.performances
        .map((p) => p.value(metric))
        .reduce((a, b) => a > b ? a : b);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Performance chart', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final option in ComparisonMetric.values)
                ChoiceChip(
                  key: ValueKey('comparison-metric-${option.name}'),
                  label: Text(option.label),
                  selected: option == metric,
                  onSelected: (_) => onChanged(option),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '${metric.label} · ${metric.higherIsBetter ? 'Higher' : 'Lower'} is better',
          ),
          const SizedBox(height: 12),
          for (final p in comparison.performances)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(
                        p.algorithm.comparisonLabel,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${metric.format(p.value(metric))} ${metric.unit}'
                            .trim(),
                      ),
                      if (best.contains(p.algorithm))
                        Text(
                          'Best',
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                      value: max == 0 ? 0 : p.value(metric) / max,
                      minHeight: 12,
                      color: best.contains(p.algorithm)
                          ? theme.colorScheme.primary
                          : theme.colorScheme.secondary.withValues(alpha: 0.55),
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
            ),
          const Text(
            'Bars use a common zero-to-maximum scale for the selected metric.',
          ),
        ],
      ),
    );
  }
}

class _ScheduleDetail extends StatelessWidget {
  final AlgorithmPerformance performance;
  const _ScheduleDetail({super.key, required this.performance});

  @override
  Widget build(BuildContext context) {
    final result = performance.result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${performance.algorithm.comparisonLabel} · ${result.totalTime} ms total · ${result.busyTime} ms busy · ${result.idleTime} ms idle',
        ),
        const SizedBox(height: 10),
        InteractiveGantt(
          result: result,
          time: result.totalTime,
          onInspect: () {},
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('Process')),
              DataColumn(label: Text('Completion (ms)'), numeric: true),
              DataColumn(label: Text('Turnaround (ms)'), numeric: true),
              DataColumn(label: Text('Waiting (ms)'), numeric: true),
              DataColumn(label: Text('Response (ms)'), numeric: true),
            ],
            rows: [
              for (final m in result.metrics)
                DataRow(
                  cells: [
                    DataCell(Text(m.process.id)),
                    DataCell(Text('${m.completion}')),
                    DataCell(Text('${m.turnaround}')),
                    DataCell(Text('${m.waiting}')),
                    DataCell(
                      Text('${performance.responseTimes[m.process.id]}'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Response = first CPU start − arrival. Throughput = completed jobs / total simulated ms (including idle). Context switches count direct changes between distinct running processes, excluding idle transitions and initial dispatch.',
        ),
      ],
    );
  }
}
