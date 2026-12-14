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
  final VoidCallback? onAddProcess;
  final VoidCallback? onOpenMonitor;
  final VoidCallback? onOpenWorkloads;
  final bool showGettingStarted;
  final VoidCallback onSimulation;
  final VoidCallback onToggleTheme;
  final bool isDark;

  const HomeScreen({
    super.key,
    required this.processes,
    required this.lastResult,
    required this.simulationTime,
    required this.onViewProcesses,
    this.onAddProcess,
    this.onOpenMonitor,
    this.onOpenWorkloads,
    this.showGettingStarted = false,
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
        padding: const EdgeInsets.fromLTRB(26, 24, 26, 36),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1320),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TopBar(
                  title: 'Dashboard',
                  subtitle: showGettingStarted
                      ? 'Monitor your Windows computer or simulate a workload'
                      : 'Your process scheduling workspace',
                  icon: Icons.space_dashboard_rounded,
                  actions: [
                    _ThemeButton(isDark: isDark, onPressed: onToggleTheme),
                  ],
                ),
                if (showGettingStarted) ...[
                  const SizedBox(height: 20),
                  _GettingStarted(
                    empty: processes.isEmpty,
                    onAddProcess: onAddProcess,
                    onOpenMonitor: onOpenMonitor,
                    onOpenWorkloads: onOpenWorkloads,
                    onViewProcesses: onViewProcesses,
                  ),
                ],
                const SizedBox(height: 28),
                _SectionHeader(
                  title: showGettingStarted
                      ? 'Simulation overview'
                      : 'System overview',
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
                          detail: running == 1
                              ? 'Active process'
                              : 'Active processes',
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
                if (processes.isEmpty)
                  _EmptyWorkloadCard(
                    onCreate: onAddProcess ?? onViewProcesses,
                    onViewProcesses: onViewProcesses,
                  )
                else ...[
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
                            const SizedBox(height: 14),
                            active,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: distribution),
                          const SizedBox(width: 14),
                          Expanded(flex: 2, child: active),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  GlassCard(
                    padding: const EdgeInsets.all(22),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 650;
                        final copy = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ready to compare scheduling algorithms?',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Run any of eight scheduling algorithms using your current process list.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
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
                                text: 'Open simulation',
                                icon: Icons.play_arrow_rounded,
                                onPressed: onSimulation,
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: onViewProcesses,
                                icon: const Icon(Icons.view_list_rounded),
                                label: const Text('View processes'),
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
                                label: const Text('View processes'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 190,
                              child: GradientButton(
                                text: 'Open simulation',
                                icon: Icons.play_arrow_rounded,
                                onPressed: onSimulation,
                              ),
                            ),
                          ],
                        );
                      },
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

  int _count(ProcessStatus status) =>
      processes.where((p) => p.status == status).length;
}

/// A persistent entry point, not a blocking onboarding wizard. The user can
/// choose monitoring or simulation independently on every visit.
class _GettingStarted extends StatelessWidget {
  final bool empty;
  final VoidCallback? onAddProcess;
  final VoidCallback? onOpenMonitor;
  final VoidCallback? onOpenWorkloads;
  final VoidCallback onViewProcesses;

  const _GettingStarted({
    required this.empty,
    required this.onAddProcess,
    required this.onOpenMonitor,
    required this.onOpenWorkloads,
    required this.onViewProcesses,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final simulation = _StartCard(
      icon: Icons.account_tree_outlined,
      title: 'Scheduling simulator',
      description:
          'Create your own hypothetical workload, set arrival and burst '
          'times, then compare eight CPU scheduling algorithms.',
      buttonLabel: empty ? 'Get started' : 'Manage processes',
      buttonKey: const ValueKey('overview-create-process'),
      onPressed: empty ? onAddProcess : onViewProcesses,
      extra: onOpenWorkloads == null
          ? null
          : OutlinedButton.icon(
              onPressed: onOpenWorkloads,
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('Open saved workloads'),
            ),
    );
    final monitor = _StartCard(
      icon: Icons.monitor_heart_outlined,
      title: 'Windows system monitor',
      description:
          'Run and pair the Windows agent to view actual CPU, RAM, disk '
          'and network activity. Track applications in Task Monitor.',
      buttonLabel: 'Open system monitor',
      buttonKey: const ValueKey('overview-open-monitor'),
      onPressed: onOpenMonitor,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          empty ? 'Choose where to begin' : 'Your workspace',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Build a scheduling workload or inspect live Windows activity. These modules work independently and can be connected when you import a monitored application.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            if (onOpenMonitor == null) return simulation;
            if (constraints.maxWidth < 720) {
              return Column(
                children: [simulation, const SizedBox(height: 12), monitor],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: simulation),
                const SizedBox(width: 12),
                Expanded(child: monitor),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _StartCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String buttonLabel;
  final Key buttonKey;
  final VoidCallback? onPressed;
  final Widget? extra;

  const _StartCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.buttonKey,
    required this.onPressed,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMonitor = icon == Icons.monitor_heart_outlined;
    final accent = isMonitor ? AppTheme.secondary : AppTheme.primary;
    return GlassCard(
      padding: const EdgeInsets.all(21),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: accent.withValues(alpha: 0.22)),
                ),
                child: Icon(icon, color: accent, size: 25),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  isMonitor ? 'LIVE TELEMETRY' : 'CPU SCHEDULING',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.35,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          GradientButton(
            key: buttonKey,
            text: buttonLabel,
            icon: isMonitor
                ? Icons.monitor_heart_outlined
                : Icons.add_rounded,
            onPressed: onPressed,
          ),
          if (extra != null) ...[
            const SizedBox(height: 10),
            extra!,
          ],
        ],
      ),
    );
  }
}

class _EmptyWorkloadCard extends StatelessWidget {
  final VoidCallback onCreate;
  final VoidCallback onViewProcesses;

  const _EmptyWorkloadCard({
    required this.onCreate,
    required this.onViewProcesses,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(26),
      radius: 22,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 820;
          final illustration = Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              gradient: AppTheme.brandGradient,
              borderRadius: BorderRadius.circular(23),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primary.withValues(alpha: 0.22),
                  blurRadius: 24,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: const Icon(
              Icons.account_tree_rounded,
              color: Colors.white,
              size: 37,
            ),
          );
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your scheduling queue is empty',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                'Add a few hypothetical processes to explore FCFS, SJF, '
                'Round Robin and the other scheduling algorithms. You can '
                'also import an application from Task Monitor.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          );
          final actions = Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 190,
                child: GradientButton(
                  text: 'Create first process',
                  icon: Icons.add_rounded,
                  onPressed: onCreate,
                ),
              ),
              OutlinedButton.icon(
                onPressed: onViewProcesses,
                icon: const Icon(Icons.view_list_rounded),
                label: const Text('Open process list'),
              ),
            ],
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                illustration,
                const SizedBox(height: 18),
                copy,
                const SizedBox(height: 20),
                actions,
              ],
            );
          }
          return Row(
            children: [
              illustration,
              const SizedBox(width: 22),
              Expanded(child: copy),
              const SizedBox(width: 20),
              actions,
            ],
          );
        },
      ),
    );
  }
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
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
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
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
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
            Text('$value', style: const TextStyle(fontWeight: FontWeight.w800)),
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
            child: const Icon(Icons.memory_rounded, color: AppTheme.success),
          ),
          const SizedBox(height: 14),
          Text(
            process == null
                ? 'No active process'
                : '${process!.id} · ${process!.name}',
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
