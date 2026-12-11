import 'package:flutter/material.dart';

import '../data/scheduler.dart';
import '../models/process_model.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_button.dart';
import '../widgets/status_pill.dart';
import '../widgets/top_bar.dart';

class HomeScreen extends StatelessWidget {
  final List<ProcessModel> processes;
  final SchedulingResult? lastResult;
  final int simulationTime;
  final VoidCallback onViewProcesses;
  final VoidCallback onSimulation;
  final VoidCallback onToggleTheme;
  final bool isDark;

  const HomeScreen({
    super.key,
    required this.processes,
    required this.lastResult,
    required this.simulationTime,
    required this.onViewProcesses,
    required this.onSimulation,
    required this.onToggleTheme,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final running = _count(ProcessStatus.running);
    final ready = _count(ProcessStatus.ready);
    final notArrived = _count(ProcessStatus.notArrived);
    final completed = _count(ProcessStatus.completed);
    final currentList = processes
        .where((p) => p.status == ProcessStatus.running)
        .toList();
    final current = currentList.isEmpty ? null : currentList.first;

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
                  title: 'Dashboard',
                  subtitle: 'Your process scheduling workspace',
                  icon: Icons.space_dashboard_rounded,
                  actions: [
                    _ThemeButton(
                      isDark: isDark,
                      onPressed: onToggleTheme,
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                _SectionHeader(
                  title: 'System overview',
                  subtitle: lastResult == null
                      ? 'Before simulation · time 0 ms'
                      : 'Simulation snapshot · time $simulationTime ms',
                ),
                const SizedBox(height: 14),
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
                        _StatCard(
                          width: width,
                          label: 'Total processes',
                          value: '${processes.length}',
                          icon: Icons.layers_rounded,
                          color: AppTheme.primary,
                          detail: 'In the queue',
                        ),
                        _StatCard(
                          width: width,
                          label: 'Running',
                          value: '$running',
                          icon: Icons.bolt_rounded,
                          color: AppTheme.success,
                          detail: running == 1 ? 'Active process' : 'Active processes',
                        ),
                        _StatCard(
                          width: width,
                          label: 'Ready',
                          value: '$ready',
                          icon: Icons.schedule_rounded,
                          color: AppTheme.info,
                          detail: 'Waiting for CPU',
                        ),
                        _StatCard(
                          width: width,
                          label: 'CPU utilization',
                          value: lastResult == null
                              ? '—'
                              : '${lastResult!.cpuUtilization.toStringAsFixed(1)}%',
                          icon: Icons.memory_rounded,
                          color: AppTheme.secondary,
                          detail: lastResult == null
                              ? 'Run a simulation'
                              : 'Full simulation',
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                 LayoutBuilder(
                   builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 850;
                     final distribution = _DistributionCard(
                      processes: processes,
                       running: running,
                       ready: ready,
                       notArrived: notArrived,
                       completed: completed,
                     );
                     final active = _ActiveProcessCard(
                       process: current,
                       result: lastResult,
                       onSimulation: onSimulation,
                     );

                     if (!wide) {
                       return Column(
                         children: [
                           distribution,
                           const SizedBox(height: 12),
                           active,
                         ],
                       );
                     }

                     return Row(
                       crossAxisAlignment: CrossAxisAlignment.start,
                       children: [
                         Expanded(flex: 3, child: distribution),
                         const SizedBox(width: 12),
                         Expanded(flex: 2, child: active),
                       ],
                     );
                   },
                 ),
                const SizedBox(height: 24),
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = constraints.maxWidth < 650;
                      final copy = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ready to compare scheduling algorithms?',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Run FCFS, SJF, Priority, or Round Robin using your current process list.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      );

                      if (compact) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            copy,
                            const SizedBox(height: 18),
                            GradientButton(
                              text: 'Run Simulation',
                              icon: Icons.play_arrow_rounded,
                              onPressed: processes.isEmpty ? null : onSimulation,
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: onViewProcesses,
                              icon: const Icon(Icons.view_list_rounded),
                              label: const Text('View Processes'),
                            ),
                          ],
                        );
                      }

                      return Row(
                        children: [
                          Expanded(child: copy),
                          const SizedBox(width: 22),
                          SizedBox(
                            width: 190,
                            child: OutlinedButton.icon(
                              onPressed: onViewProcesses,
                              icon: const Icon(Icons.view_list_rounded),
                              label: const Text('View Processes'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 190,
                            child: GradientButton(
                              text: 'Run Simulation',
                              icon: Icons.play_arrow_rounded,
                              onPressed: processes.isEmpty ? null : onSimulation,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int _count(ProcessStatus status) =>
      processes.where((p) => p.status == status).length;
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final double width;
  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.width,
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    required this.color,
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
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const Spacer(),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.75),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 17),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              detail,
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

class _DistributionCard extends StatelessWidget {
  final List<ProcessModel> processes;
  final int running;
  final int ready;
  final int notArrived;
  final int completed;

  const _DistributionCard({
    required this.processes,
    required this.running,
    required this.ready,
    required this.notArrived,
    required this.completed,
  });

  @override
  Widget build(BuildContext context) {
    final total = processes.isEmpty ? 1 : processes.length;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Process distribution',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              Text(
                '${processes.length} total',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _StateRow(
            label: 'Running',
            value: running,
            ratio: running / total,
            color: AppTheme.success,
          ),
          const SizedBox(height: 14),
          _StateRow(
            label: 'Ready',
            value: ready,
            ratio: ready / total,
            color: AppTheme.info,
          ),
          const SizedBox(height: 14),
          _StateRow(
            label: 'Not arrived',
            value: notArrived,
            ratio: notArrived / total,
            color: AppTheme.warning,
          ),
          const SizedBox(height: 14),
          _StateRow(
            label: 'Completed',
            value: completed,
            ratio: completed / total,
            color: AppTheme.secondary,
          ),
          if (processes.isNotEmpty) ...[
            const SizedBox(height: 20),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: processes
                  .where((p) => p.status == ProcessStatus.ready)
                  .take(8)
                  .map(
                    (p) => Chip(
                      avatar: const Icon(Icons.schedule_rounded, size: 15),
                      label: Text(p.id),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _StateRow extends StatelessWidget {
  final String label;
  final int value;
  final double ratio;
  final Color color;

  const _StateRow({
    required this.label,
    required this.value,
    required this.ratio,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              '$value',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0).toDouble(),
            minHeight: 6,
            backgroundColor: color.withValues(alpha: 0.09),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _ActiveProcessCard extends StatelessWidget {
  final ProcessModel? process;
  final SchedulingResult? result;
  final VoidCallback onSimulation;

  const _ActiveProcessCard({
    required this.process,
    required this.result,
    required this.onSimulation,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Current CPU',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppTheme.success.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.memory_rounded,
              color: AppTheme.success,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            process == null ? 'No active process' : '${process!.id} · ${process!.name}',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            process == null
                ? 'No process is marked as running right now.'
                : 'Remaining ${process!.remainingTime ?? process!.burstTime} ms · Priority ${process!.priority}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (process != null) ...[
            const SizedBox(height: 13),
            const StatusPill(status: 'RUNNING'),
          ],
          const SizedBox(height: 20),
          if (result != null) ...[
            Row(
              children: [
                Text(
                  'Last CPU utilization',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  '${result!.cpuUtilization.toStringAsFixed(1)}%',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: onSimulation,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text('Open simulation'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeButton extends StatelessWidget {
  final bool isDark;
  final VoidCallback onPressed;

  const _ThemeButton({required this.isDark, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      tooltip: isDark ? 'Use light theme' : 'Use dark theme',
      onPressed: onPressed,
      icon: Icon(isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
    );
  }
}
