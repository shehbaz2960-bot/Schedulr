import 'package:flutter/material.dart';

import '../data/scheduler.dart';
import '../models/process_model.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/status_pill.dart';
import '../widgets/top_bar.dart';

class ProcessesScreen extends StatefulWidget {
  final List<ProcessModel> processes;
  final int simulationTime;
  final VoidCallback onAddProcess;
  final ValueChanged<ProcessModel> onEditProcess;
  final ValueChanged<String> onDeleteProcess;
  final VoidCallback onToggleTheme;
  final bool isDark;

  const ProcessesScreen({
    super.key,
    required this.processes,
    required this.simulationTime,
    required this.onAddProcess,
    required this.onEditProcess,
    required this.onDeleteProcess,
    required this.onToggleTheme,
    required this.isDark,
  });

  @override
  State<ProcessesScreen> createState() => _ProcessesScreenState();
}

class _ProcessesScreenState extends State<ProcessesScreen> {
  final TextEditingController _searchController = TextEditingController();
  ProcessStatus? _filter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ProcessModel> get _visibleProcesses {
    final query = _searchController.text.trim().toLowerCase();

    return widget.processes.where((process) {
      final matchesQuery =
          query.isEmpty ||
          process.id.toLowerCase().contains(query) ||
          process.name.toLowerCase().contains(query);
      final matchesStatus = _filter == null || process.status == _filter;
      return matchesQuery && matchesStatus;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleProcesses;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: TopBar(
                  title: 'Processes',
                  subtitle:
                      '${widget.processes.length} processes · time ${widget.simulationTime} ms',
                  icon: Icons.view_list_rounded,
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
                    const SizedBox(width: 4),
                    IconButton.filled(
                      tooltip: 'Add process',
                      onPressed: widget.onAddProcess,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _Toolbar(
                        controller: _searchController,
                        filter: _filter,
                        onSearchChanged: (_) => setState(() {}),
                        onFilterChanged: (value) =>
                            setState(() => _filter = value),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: visible.isEmpty
                          ? _EmptyProcesses(
                              hasProcesses: widget.processes.isNotEmpty,
                              onAdd: widget.onAddProcess,
                              onClearFilters: () {
                                _searchController.clear();
                                setState(() => _filter = null);
                              },
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final twoColumns = constraints.maxWidth >= 880;
                                final padding = const EdgeInsets.fromLTRB(
                                  20,
                                  0,
                                  20,
                                  28,
                                );

                                if (twoColumns) {
                                  return GridView.builder(
                                    padding: padding,
                                    itemCount: visible.length,
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: 2,
                                          crossAxisSpacing: 12,
                                          mainAxisSpacing: 12,
                                          mainAxisExtent: 250,
                                        ),
                                    itemBuilder: (context, index) =>
                                        _ProcessCard(
                                          process: visible[index],
                                          onEdit: () =>
                                              _showEditDialog(visible[index]),
                                          onDelete: () =>
                                              _confirmDelete(visible[index]),
                                        ),
                                  );
                                }

                                return ListView.separated(
                                  padding: padding,
                                  itemCount: visible.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (context, index) => _ProcessCard(
                                    process: visible[index],
                                    onEdit: () =>
                                        _showEditDialog(visible[index]),
                                    onDelete: () =>
                                        _confirmDelete(visible[index]),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(ProcessModel process) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete process?'),
        content: Text(
          'Remove ${process.id} · ${process.name} from the process list?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      widget.onDeleteProcess(process.id);
    }
  }

  Future<void> _showEditDialog(ProcessModel process) async {
    final name = TextEditingController(text: process.name);
    final arrival = TextEditingController(text: '${process.arrivalTime}');
    final burst = TextEditingController(text: '${process.burstTime}');
    final priority = TextEditingController(text: '${process.priority}');
    final formKey = GlobalKey<FormState>();

    final updated = await showDialog<ProcessModel>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.edit_rounded, color: AppTheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text('Edit ${process.id}')),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'Process name',
                      prefixIcon: Icon(Icons.label_outline_rounded),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a process name'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: arrival,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Arrival time',
                      suffixText: 'ms',
                      prefixIcon: Icon(Icons.login_rounded),
                    ),
                    validator: (value) =>
                        _numberValidator(value, allowZero: true),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: burst,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Burst time',
                      suffixText: 'ms',
                      prefixIcon: Icon(Icons.timer_outlined),
                    ),
                    validator: (value) =>
                        _numberValidator(value, max: Scheduler.maxTotalBurst),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: priority,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Priority',
                      prefixIcon: Icon(Icons.flag_outlined),
                    ),
                    validator: _numberValidator,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(
                dialogContext,
                ProcessModel(
                  id: process.id,
                  name: name.text.trim(),
                  arrivalTime: int.parse(arrival.text),
                  burstTime: int.parse(burst.text),
                  priority: int.parse(priority.text),
                  status: process.status,
                ),
              );
            },
            child: const Text('Save changes'),
          ),
        ],
      ),
    );

    name.dispose();
    arrival.dispose();
    burst.dispose();
    priority.dispose();

    if (updated != null) {
      widget.onEditProcess(updated);
    }
  }

  String? _numberValidator(
    String? value, {
    bool allowZero = false,
    int max = Scheduler.maxInputValue,
  }) {
    final number = int.tryParse(value ?? '');
    final min = allowZero ? 0 : 1;
    if (number == null || number < min || number > max) {
      return 'Enter $min–$max';
    }
    return null;
  }
}

class _Toolbar extends StatelessWidget {
  final TextEditingController controller;
  final ProcessStatus? filter;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<ProcessStatus?> onFilterChanged;

  const _Toolbar({
    required this.controller,
    required this.filter,
    required this.onSearchChanged,
    required this.onFilterChanged,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 900;
        final search = TextField(
          controller: controller,
          onChanged: onSearchChanged,
          decoration: const InputDecoration(
            hintText: 'Search by name or process ID',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        );
        final filters = Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            _filterChip(context, 'All', null),
            _filterChip(context, 'Running', ProcessStatus.running),
            _filterChip(context, 'Ready', ProcessStatus.ready),
            _filterChip(context, 'Not arrived', ProcessStatus.notArrived),
            _filterChip(context, 'Completed', ProcessStatus.completed),
          ],
        );

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [search, const SizedBox(height: 10), filters],
          );
        }

        return Row(
          children: [
            Expanded(child: search),
            const SizedBox(width: 14),
            filters,
          ],
        );
      },
    );
  }

  Widget _filterChip(BuildContext context, String label, ProcessStatus? value) {
    final selected = filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onFilterChanged(value),
    );
  }
}

class _ProcessCard extends StatelessWidget {
  final ProcessModel process;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProcessCard({
    required this.process,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GlassCard(
      padding: const EdgeInsets.all(17),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(
                  process.id,
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      process.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Priority ${process.priority}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Process actions',
                onSelected: (value) {
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline_rounded),
                      title: Text('Delete'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: StatusPill(status: process.statusText),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: theme.dividerColor),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  icon: Icons.login_rounded,
                  label: 'Arrival',
                  value: '${process.arrivalTime} ms',
                ),
              ),
              Expanded(
                child: _Metric(
                  icon: Icons.timer_outlined,
                  label: 'Burst',
                  value: '${process.burstTime} ms',
                ),
              ),
              Expanded(
                child: _Metric(
                  icon: Icons.flag_outlined,
                  label: 'Priority',
                  value: '${process.priority}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 4,
            children: [
              Text(
                'Remaining: ${process.remainingTime ?? process.burstTime} ms',
              ),
              Text(
                'Completed at: ${process.completionTime == null ? "—" : "${process.completionTime} ms"}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _Metric({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 7),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyProcesses extends StatelessWidget {
  final bool hasProcesses;
  final VoidCallback onAdd;
  final VoidCallback onClearFilters;

  const _EmptyProcesses({
    required this.hasProcesses,
    required this.onAdd,
    required this.onClearFilters,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.inbox_outlined,
                color: AppTheme.primary,
                size: 30,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              hasProcesses ? 'No matching processes' : 'No processes yet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              hasProcesses
                  ? 'Try a different search or clear the current filter.'
                  : 'Add your first process to start scheduling.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: hasProcesses ? onClearFilters : onAdd,
              icon: Icon(
                hasProcesses ? Icons.filter_alt_off : Icons.add_rounded,
              ),
              label: Text(hasProcesses ? 'Clear filters' : 'Add process'),
            ),
          ],
        ),
      ),
    );
  }
}
