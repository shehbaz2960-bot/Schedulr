import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/cloud/auth_screen.dart';
import 'package:schedulr/cloud/workspace.dart';
import 'package:schedulr/models/process_model.dart';
import 'package:schedulr/screens/add_process_screen.dart';
import 'package:schedulr/screens/app_shell.dart';
import 'package:schedulr/screens/home_screen.dart';
import 'package:schedulr/screens/processes_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// This test only navigates between forms. Never construct a real SDK client
// inside the widget test: its refresh timer and JSON isolate can outlive it.
class _NavigationOnlyClient implements SupabaseClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
    'Unexpected Supabase call: ${invocation.memberName}',
  );
}

class _MemoryWorkspace implements WorkspaceRepository {
  CloudWorkspace current = const CloudWorkspace(null, []);
  bool failSave = false;
  int saves = 0;

  @override
  SupabaseClient get client => throw UnimplementedError('No network in tests');

  @override
  Future<CloudWorkspace> load() async => current;

  @override
  Future<CloudWorkspace> save(
    List<ProcessModel> processes,
    int? revision,
  ) async {
    saves++;
    if (failSave || revision != current.revision) {
      throw StateError('Save failed');
    }
    current = CloudWorkspace((revision ?? 0) + 1, List.of(processes));
    return current;
  }
}

Widget _workspace(_MemoryWorkspace repository) => MaterialApp(
  home: AppShell(
    themeMode: ThemeMode.light,
    onToggleTheme: () {},
    workspaceRepository: repository,
    accountEmail: 'test@example.com',
    accountName: 'Test user',
    onSignOut: () async {},
  ),
);

const _worker = ProcessModel(
  id: '',
  name: 'Worker',
  burstTime: 3,
  arrivalTime: 0,
  priority: 1,
);

void main() {
  testWidgets(
    'Login, registration, verification and recovery have distinct views',
    (tester) async {
      final client = _NavigationOnlyClient();
      await tester.pumpWidget(
        MaterialApp(
          home: AuthScreen(client: client, onRecoveryVerification: (_) {}),
        ),
      );
      expect(find.widgetWithText(FilledButton, 'Login'), findsOneWidget);
      await tester.ensureVisible(find.text('Create an account'));
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('Confirm password'), findsOneWidget);
      await tester.ensureVisible(find.text('Back to Login'));
      await tester.tap(find.text('Back to Login'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('I have a verification code'));
      await tester.tap(find.text('I have a verification code'));
      await tester.pumpAndSettle();
      expect(find.text('Six-digit code'), findsOneWidget);
      await tester.ensureVisible(find.text('Back to Login'));
      await tester.tap(find.text('Back to Login'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FilledButton, 'Send recovery code'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('I have a recovery code'));
      await tester.tap(find.text('I have a recovery code'));
      await tester.pumpAndSettle();
      expect(find.text('Enter recovery code'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('New account is empty and process changes save automatically', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MemoryWorkspace();
    await tester.pumpWidget(_workspace(repository));
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeScreen>(find.byType(HomeScreen)).processes,
      isEmpty,
    );
    expect(repository.saves, 0);
    final add = tester.widget<AddProcessScreen>(
      find.byType(AddProcessScreen, skipOffstage: false),
    );
    add.onSave(_worker);
    await tester.pumpAndSettle();
    expect(repository.current.processes.single.name, 'Worker');
    expect(repository.saves, 1);
    final manager = tester.widget<ProcessesScreen>(
      find.byType(ProcessesScreen),
    );
    manager.onEditProcess(
      const ProcessModel(
        id: 'P1',
        name: 'Edited',
        burstTime: 4,
        arrivalTime: 0,
        priority: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.current.processes.single.name, 'Edited');
    tester
        .widget<ProcessesScreen>(find.byType(ProcessesScreen))
        .onDeleteProcess('P1');
    await tester.pumpAndSettle();
    expect(repository.current.processes, isEmpty);
    expect(repository.saves, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Saved data loads without samples; failed save retains local changes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _MemoryWorkspace()
        ..current = const CloudWorkspace(2, [
          ProcessModel(
            id: 'P1',
            databaseId: '1',
            name: 'Saved',
            burstTime: 2,
            arrivalTime: 0,
            priority: 1,
          ),
        ]);
      await tester.pumpWidget(_workspace(repository));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<HomeScreen>(find.byType(HomeScreen))
            .processes
            .single
            .name,
        'Saved',
      );
      expect(find.text('Load Sample Workload'), findsNothing);
      repository.failSave = true;
      tester
          .widget<AddProcessScreen>(
            find.byType(AddProcessScreen, skipOffstage: false),
          )
          .onSave(_worker);
      await tester.pumpAndSettle();
      expect(repository.current.processes.length, 1);
      expect(
        tester
            .widget<ProcessesScreen>(find.byType(ProcessesScreen))
            .processes
            .length,
        2,
      );
      expect(find.text('Cloud · Unsaved changes'), findsOneWidget);
      repository.failSave = false;
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repository.current.processes.length, 2);
      expect(find.text('Cloud · Up to date'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'New workspace guides users to manual creation without sample data',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _MemoryWorkspace();
      await tester.pumpWidget(_workspace(repository));
      await tester.pumpAndSettle();
      expect(find.text('Load Sample Workload'), findsNothing);
      expect(find.text('Get started'), findsOneWidget);
      expect(repository.current.processes, isEmpty);
      expect(repository.saves, 0);
      await tester.tap(find.byKey(const ValueKey('overview-create-process')));
      await tester.pumpAndSettle();
      expect(find.byType(AddProcessScreen), findsOneWidget);
      expect(repository.current.processes, isEmpty);
      expect(repository.saves, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
