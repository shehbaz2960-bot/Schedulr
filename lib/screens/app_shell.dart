import 'package:flutter/material.dart';

import '../cloud/workspace.dart';
import '../cloud/workload_library.dart';
import 'workload_library_dialog.dart';
import '../cloud/monitoring.dart';
import '../data/mock_data.dart';
import '../data/scheduler.dart';
import '../data/simulation_snapshot.dart';
import '../models/process_model.dart';
import '../theme/app_theme.dart';
import 'add_process_screen.dart';
import 'comparison_screen.dart';
import 'home_screen.dart';
import 'monitor_screen.dart';
import 'processes_screen.dart';
import 'simulate_screen.dart';

class AppShell extends StatefulWidget {
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;
  final WorkspaceRepository? workspaceRepository;
  final MonitoringRepository? monitoringRepository;
  final WorkloadLibraryRepository? libraryRepository;
  final String? accountEmail;
  final String? accountName;
  final Future<void> Function()? onSignOut;

  const AppShell({
    super.key,
    required this.themeMode,
    required this.onToggleTheme,
    this.workspaceRepository,
    this.monitoringRepository,
    this.libraryRepository,
    this.accountEmail,
    this.accountName,
    this.onSignOut,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int selectedIndex = 0;
  late List<ProcessModel> processes;
  int processRevision = 0;
  int simulationTime = 0;
  SchedulingResult? lastSimulationResult;
  int? _cloudRevision;
  bool _cloudBusy = false;
  bool _cloudLoaded = false;
  bool _cloudDirty = false;
  String? _cloudError;

  @override
  void initState() {
    super.initState();
    processes = widget.workspaceRepository == null
        ? List<ProcessModel>.of(MockData.processes)
        : <ProcessModel>[];
    if (widget.workspaceRepository != null) {
      _cloudBusy = true;
      _loadCloud(initial: true);
    }
  }

  bool get _isDark => widget.themeMode == ThemeMode.dark;

  void _selectPage(int index) {
    setState(() => selectedIndex = index);
  }

  void _selectNavigation(int index) =>
      _selectPage(index >= 3 ? index + 1 : index);

  // Process labels are scenario-local and follow insertion order.
  void _renumberProcesses() {
    for (var i = 0; i < processes.length; i++) {
      final process = processes[i];
      final id = 'P${i + 1}';
      if (process.id == id) continue;
      processes[i] = ProcessModel(
        id: id,
        databaseId: process.databaseId,
        name: process.name,
        burstTime: process.burstTime,
        arrivalTime: process.arrivalTime,
        priority: process.priority,
        status: process.status,
        remainingTime: process.remainingTime,
        completionTime: process.completionTime,
      );
    }
  }

  bool get _canEdit =>
      widget.workspaceRepository == null || (_cloudLoaded && !_cloudBusy);

  void _addProcess(ProcessModel process) {
    if (!_canEdit) return;
    final saved = ProcessModel(
      id: 'P${processes.length + 1}',
      name: process.name,
      burstTime: process.burstTime,
      arrivalTime: process.arrivalTime,
      priority: process.priority,
      status: ProcessStatus.ready,
    );

    setState(() {
      processes.add(saved);
      selectedIndex = 1;
      lastSimulationResult = null;
      simulationTime = 0;
      processRevision++;
      _cloudDirty = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${saved.id} added to the process list')),
    );
    _autoSave();
  }

  void _updateProcess(ProcessModel updated) {
    if (!_canEdit) return;
    final index = processes.indexWhere((p) => p.id == updated.id);
    if (index == -1) return;

    setState(() {
      processes[index] = ProcessModel(
        id: updated.id,
        databaseId: processes[index].databaseId,
        name: updated.name,
        arrivalTime: updated.arrivalTime,
        burstTime: updated.burstTime,
        priority: updated.priority,
      );
      lastSimulationResult = null;
      simulationTime = 0;
      processRevision++;
      _cloudDirty = true;
    });

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('${updated.id} updated')));
    _autoSave();
  }

  void _deleteProcess(String id) {
    if (!_canEdit) return;
    setState(() {
      processes.removeWhere((p) => p.id == id);
      _renumberProcesses();
      lastSimulationResult = null;
      simulationTime = 0;
      processRevision++;
      _cloudDirty = true;
    });

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$id deleted')));
    _autoSave();
  }

  void _autoSave() {
    if (widget.workspaceRepository != null && _cloudLoaded && !_cloudBusy) {
      _saveCloud(automatic: true);
    }
  }

  void _storeSimulationResult(SchedulingResult? result) {
    setState(() {
      lastSimulationResult = result;
      simulationTime = 0;
    });
  }

  void _setSimulationTime(int time) {
    setState(() => simulationTime = time);
  }

  Future<bool> _confirmDiscard() async {
    if (!_cloudDirty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Discard unsaved changes?'),
            content: const Text(
              'Changes since the last cloud save will be lost.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Discard'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _loadCloud({bool initial = false}) async {
    if (!initial) {
      if (_cloudBusy) return;
      if (!await _confirmDiscard() || !mounted) return;
      setState(() {
        _cloudBusy = true;
        _cloudError = null;
      });
    }
    try {
      final loaded = await widget.workspaceRepository!.load();
      if (!mounted) return;
      setState(() {
        _cloudRevision = loaded.revision;
        processes = List<ProcessModel>.of(loaded.processes);
        _cloudLoaded = true;
        _cloudDirty = false;
        _cloudError = null;
        lastSimulationResult = null;
        simulationTime = 0;
        processRevision++;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _cloudError = 'Could not load cloud workspace. Check connection and run the Supabase schema.',
        );
      }
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _saveCloud({bool automatic = false}) async {
    if (_cloudBusy || !_cloudLoaded) return;
    setState(() {
      _cloudBusy = true;
      _cloudError = null;
    });
    try {
      final saved = await widget.workspaceRepository!.save(
        List<ProcessModel>.of(processes),
        _cloudRevision,
      );
      if (!mounted) return;
      setState(() {
        // Save preserves the input order and values; attach returned permanent IDs.
        processes = List<ProcessModel>.of(saved.processes);
        _cloudRevision = saved.revision;
        _cloudDirty = false;
      });
      if (!automatic) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Workspace saved to Supabase')),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _cloudError = 'Save failed. Your edits are still in this session. Retry Save after checking your connection and process limits. If another device saved changes, reload only if you intend to discard local edits.',
        );
      }
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _signOut() async {
    if (_cloudBusy) return;
    if (!await _confirmDiscard() || !mounted) return;
    setState(() => _cloudBusy = true);
    try {
      await widget.onSignOut!();
    } catch (_) {
      if (mounted) {
        setState(() => _cloudError = 'Could not sign out. Try again.');
      }
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _showAccount() async {
    final signOut = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('My account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.accountName != null) ...[
              Text(
                widget.accountName!,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
            ],
            SelectableText(widget.accountEmail ?? 'Signed in'),
            const SizedBox(height: 12),
            const Text(
              'Your current workspace is private to this account. Changes are saved automatically when connected.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (signOut == true && mounted) await _signOut();
  }

  Future<void> _openLibrary({required bool history}) async {
    if (!_canEdit || widget.libraryRepository == null) return;
    final inputs = await showDialog<List<ProcessModel>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => WorkloadLibraryDialog(
        repository: widget.libraryRepository!,
        current: List.of(processes),
        history: history,
      ),
    );
    if (!mounted || inputs == null || !_canEdit) return;
    setState(() {
      processes = inputs;
      processRevision++;
      lastSimulationResult = null;
      simulationTime = 0;
      _cloudDirty = true;
      selectedIndex = 1;
    });
    _autoSave();
  }

  Widget _cloudToolbar() {
    final theme = Theme.of(context);
    final status = _cloudBusy
        ? 'Cloud · Syncing'
        : !_cloudLoaded
        ? 'Cloud · Not loaded'
        : _cloudDirty
        ? 'Cloud · Unsaved changes'
        : 'Cloud · Up to date';
    final statusColor = _cloudBusy
        ? AppTheme.info
        : !_cloudLoaded || _cloudDirty
        ? AppTheme.warning
        : AppTheme.success;

    final actions = Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          onPressed: _cloudBusy || !_cloudLoaded || !_cloudDirty
              ? null
              : () => _saveCloud(),
          icon: const Icon(Icons.cloud_upload_outlined, size: 18),
          label: const Text('Save'),
        ),
        TextButton.icon(
          onPressed: _cloudBusy ? null : () => _loadCloud(),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Reload'),
        ),
        if (widget.libraryRepository != null) ...[
          TextButton.icon(
            onPressed: _canEdit ? () => _openLibrary(history: false) : null,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('Workloads'),
          ),
          TextButton.icon(
            onPressed: _canEdit ? () => _openLibrary(history: true) : null,
            icon: const Icon(Icons.history_rounded, size: 18),
            label: const Text('History'),
          ),
        ],
        TextButton.icon(
          onPressed: _cloudBusy ? null : _showAccount,
          icon: const Icon(Icons.account_circle_outlined, size: 18),
          label: const Text('Account'),
        ),
        OutlinedButton.icon(
          onPressed: _cloudBusy ? null : _signOut,
          icon: const Icon(Icons.logout_rounded, size: 17),
          label: const Text('Logout'),
        ),
      ],
    );

    final statusBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: statusColor.withValues(alpha: 0.35),
                  blurRadius: 7,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          Text(
            status,
            style: theme.textTheme.labelMedium?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: theme.brightness == Brightness.dark ? 0.14 : 0.035,
            ),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 1120) {
                return Row(
                  children: [
                    statusBadge,
                    const Spacer(),
                    actions,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  statusBadge,
                  const SizedBox(height: 8),
                  actions,
                ],
              );
            },
          ),
          if (_cloudError != null) ...[
            const SizedBox(height: 7),
            Text(
              _cloudError!,
              style: TextStyle(
                color: theme.colorScheme.error,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = SimulationSnapshot.at(
      processes,
      lastSimulationResult,
      simulationTime,
    );
    final screens = <Widget>[
      HomeScreen(
        processes: snapshot.processes,
        simulationTime: snapshot.time,
        lastResult: lastSimulationResult,
        onViewProcesses: () => _selectPage(1),
        onAddProcess: widget.workspaceRepository == null || !_canEdit
            ? null
            : () => _selectPage(3),
        onOpenMonitor: widget.monitoringRepository == null
            ? null
            : () => _selectPage(5),
        onOpenWorkloads: widget.libraryRepository == null || !_canEdit
            ? null
            : () => _openLibrary(history: false),
        showGettingStarted: widget.workspaceRepository != null,
        onSimulation: () => _selectPage(2),
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
      ProcessesScreen(
        processes: snapshot.processes,
        simulationTime: snapshot.time,
        onAddProcess: () => _selectPage(3),
        onEditProcess: _updateProcess,
        onDeleteProcess: _deleteProcess,
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
      SimulateScreen(
        key: ValueKey(processRevision),
        isActive: selectedIndex == 2,
        processes: processes,
        onResultChanged: _storeSimulationResult,
        onSaveResult: widget.libraryRepository == null
            ? null
            : (algorithm, quantum, result) =>
                  widget.libraryRepository!.saveSimulation(
                    List.of(processes),
                    algorithm,
                    quantum,
                    result,
                  ),
        snapshot: snapshot,
        result: lastSimulationResult,
        onTimeChanged: _setSimulationTime,
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
      AddProcessScreen(
        onSave: _addProcess,
        onBack: () => _selectPage(1),
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
      ComparisonScreen(
        key: ValueKey('comparison-$processRevision'),
        processes: processes,
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
      if (widget.monitoringRepository != null)
        selectedIndex == 5
            ? MonitorScreen(
                repository: widget.monitoringRepository!,
                onImport: _canEdit
                    ? (process) {
                        if (processes.length >= Scheduler.maxProcesses ||
                            processes.fold<int>(
                                  process.burstTime,
                                  (sum, p) => sum + p.burstTime,
                                ) >
                                Scheduler.maxTotalBurst) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Workload limit reached. Remove a process or reduce burst times first.',
                              ),
                            ),
                          );
                          return;
                        }
                        _addProcess(process);
                      }
                    : null,
                onToggleTheme: widget.onToggleTheme,
                isDark: _isDark,
              )
            : const SizedBox.shrink(),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 980;
        final navIndex = selectedIndex == 3
            ? 1
            : selectedIndex >= 4
            ? selectedIndex - 1
            : selectedIndex;

        final extended = constraints.maxWidth >= 1260;
        final workspace = Row(
          children: [
            if (useRail)
              NavigationRail(
                extended: extended,
                useIndicator: true,
                minExtendedWidth: 238,
                selectedIndex: navIndex,
                onDestinationSelected: _selectNavigation,
                groupAlignment: -0.72,
                leading: Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 26),
                  child: extended
                      ? SizedBox(
                          width: 202,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  _BrandMark(),
                                  SizedBox(width: 11),
                                  Text(
                                    'Schedulr',
                                    style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              Text(
                                'WORKSPACE',
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ],
                          ),
                        )
                      : const _BrandMark(),
                ),
                destinations: [
                  const NavigationRailDestination(
                    icon: Icon(Icons.grid_view_rounded),
                    selectedIcon: Icon(Icons.grid_view_rounded),
                    label: Text('Dashboard'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(Icons.view_list_outlined),
                    selectedIcon: Icon(Icons.view_list_rounded),
                    label: Text('Processes'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(Icons.play_circle_outline_rounded),
                    selectedIcon: Icon(Icons.play_circle_fill_rounded),
                    label: Text('Simulation'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(Icons.analytics_outlined),
                    selectedIcon: Icon(Icons.analytics_rounded),
                    label: Text('Compare'),
                  ),
                  if (widget.monitoringRepository != null)
                    const NavigationRailDestination(
                      icon: Icon(Icons.monitor_heart_outlined),
                      label: Text('Monitor'),
                    ),
                ],
              ),
            if (useRail)
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: Theme.of(context).dividerColor,
              ),
            Expanded(
              key: const ValueKey('workspace'),
              child: IndexedStack(index: selectedIndex, children: screens),
            ),
          ],
        );
        return Scaffold(
          body: widget.workspaceRepository == null
              ? workspace
              : SafeArea(
                  child: Column(
                    children: [
                      _cloudToolbar(),
                      Expanded(
                        child: _cloudLoaded
                            ? AbsorbPointer(
                                absorbing: _cloudBusy,
                                child: workspace,
                              )
                            : Center(
                                child: _cloudBusy
                                    ? const CircularProgressIndicator()
                                    : const Text(
                                        'Reload to open your cloud workspace.',
                                      ),
                              ),
                      ),
                    ],
                  ),
                ),
          bottomNavigationBar: useRail
              ? null
              : NavigationBar(
                  selectedIndex: navIndex,
                  onDestinationSelected: _cloudBusy ? null : _selectNavigation,
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view_rounded),
                      label: 'Home',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.view_list_outlined),
                      selectedIcon: Icon(Icons.view_list_rounded),
                      label: 'Processes',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.play_circle_outline_rounded),
                      selectedIcon: Icon(Icons.play_circle_fill_rounded),
                      label: 'Simulate',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.analytics_outlined),
                      selectedIcon: Icon(Icons.analytics_rounded),
                      label: 'Compare',
                    ),
                    if (widget.monitoringRepository != null)
                      const NavigationDestination(
                        icon: Icon(Icons.monitor_heart_outlined),
                        label: 'Monitor',
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        gradient: AppTheme.brandGradient,
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Icon(Icons.memory_rounded, color: Colors.white, size: 22),
    );
  }
}
