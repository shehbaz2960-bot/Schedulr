import 'package:flutter/material.dart';

import '../data/mock_data.dart';
import '../data/scheduler.dart';
import '../models/process_model.dart';
import '../theme/app_theme.dart';
import 'add_process_screen.dart';
import 'home_screen.dart';
import 'processes_screen.dart';
import 'simulate_screen.dart';

class AppShell extends StatefulWidget {
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  const AppShell({
    super.key,
    required this.themeMode,
    required this.onToggleTheme,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int selectedIndex = 0;
  late List<ProcessModel> processes;
  int nextProcessNumber = 1;
  SchedulingResult? lastSimulationResult;

  @override
  void initState() {
    super.initState();
    processes = List<ProcessModel>.from(MockData.processes);
    nextProcessNumber = processes.length + 1;
  }

  bool get _isDark => widget.themeMode == ThemeMode.dark;

  void _selectPage(int index) {
    setState(() => selectedIndex = index);
  }

  void _addProcess(ProcessModel process) {
    final saved = ProcessModel(
      id: 'P$nextProcessNumber',
      name: process.name,
      burstTime: process.burstTime,
      arrivalTime: process.arrivalTime,
      priority: process.priority,
      status: ProcessStatus.ready,
    );

    setState(() {
      processes.add(saved);
      nextProcessNumber++;
      selectedIndex = 1;
      lastSimulationResult = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${saved.id} added to the process list')),
    );
  }

  void _updateProcess(ProcessModel updated) {
    final index = processes.indexWhere((p) => p.id == updated.id);
    if (index == -1) return;

    setState(() {
      processes[index] = updated;
      lastSimulationResult = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${updated.id} updated')),
    );
  }

  void _deleteProcess(String id) {
    setState(() {
      processes.removeWhere((p) => p.id == id);
      lastSimulationResult = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$id deleted')),
    );
  }

  void _storeSimulationResult(SchedulingResult result) {
    setState(() => lastSimulationResult = result);
  }

  @override
  Widget build(BuildContext context) {
    final screens = <Widget>[
      HomeScreen(
        processes: processes,
        lastResult: lastSimulationResult,
        onViewProcesses: () => _selectPage(1),
        onSimulation: () => _selectPage(2),
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
      ProcessesScreen(
        processes: processes,
        onAddProcess: () => _selectPage(3),
        onEditProcess: _updateProcess,
        onDeleteProcess: _deleteProcess,
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
      SimulateScreen(
        key: ValueKey(
          processes
              .map((p) => '${p.id}:${p.arrivalTime}:${p.burstTime}:${p.priority}:${p.status.name}')
              .join('|'),
        ),
        processes: processes,
        onResultChanged: _storeSimulationResult,
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
      AddProcessScreen(
        onSave: _addProcess,
        onBack: () => _selectPage(1),
        onToggleTheme: widget.onToggleTheme,
        isDark: _isDark,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 980;
        final navIndex = selectedIndex == 3 ? 1 : selectedIndex;

        if (useRail) {
          final extended = constraints.maxWidth >= 1260;

          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  extended: extended,
                  minExtendedWidth: 210,
                  selectedIndex: navIndex,
                  onDestinationSelected: _selectPage,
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
                                Text(
                                  'Schedulr',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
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
                  ],
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: Theme.of(context).dividerColor,
                ),
                Expanded(
                  child: IndexedStack(
                    index: selectedIndex,
                    children: screens,
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: IndexedStack(index: selectedIndex, children: screens),
          bottomNavigationBar: NavigationBar(
            selectedIndex: navIndex,
            onDestinationSelected: _selectPage,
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
