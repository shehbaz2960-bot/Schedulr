import 'package:flutter/material.dart';

import '../cloud/workspace.dart';
import '../data/mock_data.dart';
import '../data/scheduler.dart';
import '../data/simulation_snapshot.dart';
import '../models/process_model.dart';
import '../theme/app_theme.dart';
import 'add_process_screen.dart';
import 'comparison_screen.dart';
import 'home_screen.dart';
import 'processes_screen.dart';
import 'simulate_screen.dart';

class AppShell extends StatefulWidget {
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;
  final WorkspaceRepository? workspaceRepository;
  final String? accountEmail;
  final String? accountName;
  final Future<void> Function()? onSignOut;

  const AppShell({
    super.key,
    required this.themeMode,
    required this.onToggleTheme,
    this.workspaceRepository,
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

  void _selectNavigation(int index) => _selectPage(index == 3 ? 4 : index);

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

  void _loadSampleWorkload() {
    if (!_canEdit || processes.isNotEmpty) return;
    setState(() {
      processes = List<ProcessModel>.of(MockData.processes);
      lastSimulationResult = null;
      simulationTime = 0;
      processRevision++;
      _cloudDirty = true;
      selectedIndex = 1;
    });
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

  Widget _cloudToolbar() => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _cloudBusy
                    ? 'Cloud · Syncing…'
                    : !_cloudLoaded
                    ? 'Cloud · Not loaded'
                    : _cloudDirty
                    ? 'Cloud · Unsaved changes'
                    : 'Cloud · Up to date',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              TextButton.icon(
                onPressed: _cloudBusy || !_cloudLoaded || !_cloudDirty
                    ? null
                    : () => _saveCloud(),
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Save'),
              ),
              TextButton.icon(
                onPressed: _cloudBusy ? null : () => _loadCloud(),
                icon: const Icon(Icons.cloud_download_outlined),
                label: const Text('Reload'),
              ),
              if (_cloudLoaded && processes.isEmpty)
                TextButton.icon(
                  onPressed: _cloudBusy ? null : _loadSampleWorkload,
                  icon: const Icon(Icons.science_outlined),
                  label: const Text('Load Sample Workload'),
                ),
              TextButton.icon(
                onPressed: _cloudBusy ? null : _showAccount,
                icon: const Icon(Icons.account_circle_outlined),
                label: const Text('Account'),
              ),
              TextButton(
                onPressed: _cloudBusy ? null : _signOut,
                child: const Text('Logout'),
              ),
            ],
          ),
          if (_cloudError != null)
            Text(
              _cloudError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
  );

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
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 980;
        final navIndex = selectedIndex == 3
            ? 1
            : selectedIndex == 4
            ? 3
            : selectedIndex;

        final extended = constraints.maxWidth >= 1260;
        final workspace = Row(
          children: [
            if (useRail)
              NavigationRail(
                extended: extended,
                minExtendedWidth: 210,
                selectedIndex: navIndex,
                onDestinationSelected: _selectNavigation,
                groupAlignment: -0.72,
                leading: Padding(
                  padding: const EdgeInsets.only(top: 18, bottom: 20),
                  child: extended
                      ? const SizedBox(
                          width: 170,
                          child: Row(
                            children: [
                              _BrandMark(),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'Schedulr',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : const _BrandMark(),
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.grid_view_rounded),
                    selectedIcon: Icon(Icons.grid_view_rounded),
                    label: Text('Dashboard'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.view_list_outlined),
                    selectedIcon: Icon(Icons.view_list_rounded),
                    label: Text('Processes'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.play_circle_outline_rounded),
                    selectedIcon: Icon(Icons.play_circle_fill_rounded),
                    label: Text('Simulation'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.analytics_outlined),
                    selectedIcon: Icon(Icons.analytics_rounded),
                    label: Text('Compare'),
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
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view_rounded),
                      label: 'Home',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.view_list_outlined),
                      selectedIcon: Icon(Icons.view_list_rounded),
                      label: 'Processes',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.play_circle_outline_rounded),
                      selectedIcon: Icon(Icons.play_circle_fill_rounded),
                      label: 'Simulate',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.analytics_outlined),
                      selectedIcon: Icon(Icons.analytics_rounded),
                      label: 'Compare',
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
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.primary, AppTheme.secondary],
        ),
        borderRadius: BorderRadius.circular(13),
      ),
      child: const Icon(Icons.memory_rounded, color: Colors.white, size: 22),
    );
  }
}
