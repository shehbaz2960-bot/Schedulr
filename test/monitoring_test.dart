import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/cloud/monitoring.dart';
import 'package:schedulr/screens/monitor_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeMonitor implements MonitoringRepository {
  MonitorDevice? device;
  int reads = 0;
  @override
  SupabaseClient get client => throw UnsupportedError('No network in tests');
  @override
  String get userId => 'test-user';
  @override
  Future<MonitorDevice?> load() async {
    reads++;
    return device;
  }

  @override
  Future<DevicePairingCode> createPairingCode({
    required String deviceName,
  }) async => DevicePairingCode(
    code: 'ABCDEF1234567890',
    deviceName: deviceName,
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
  );
  @override
  Future<void> disconnect() async {
    device = null;
  }
}

void main() {
  test('Device status requires connected recent telemetry', () {
    final now = DateTime.utc(2026, 1, 1, 12);
    MonitorDevice device(bool connected, int seconds) =>
        MonitorDevice.fromJson({
          'device_name': 'Laptop',
          'connected': connected,
          'last_seen_at': now
              .subtract(Duration(seconds: seconds))
              .toIso8601String(),
          'snapshot': {'cpu_percent': 31.5},
        });
    expect(device(true, 5).isOnline(now), isTrue);
    expect(device(true, 20).isOnline(now), isFalse);
    expect(device(false, 0).isOnline(now), isFalse);
    expect(
      const MonitorDevice(name: 'Laptop', connected: true).isOnline(now),
      isFalse,
    );
  });

  testWidgets('Monitor shows actual readings and refreshes while mounted', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _FakeMonitor()
      ..device = MonitorDevice(
        name: 'Laptop',
        connected: true,
        lastSeen: DateTime.now(),
        snapshot: {
          'cpu_percent': 31.5,
          'memory_percent': 55,
          'disk_percent': 42,
        },
      );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonitorScreen(
            repository: repo,
            onToggleTheme: () {},
            isDark: false,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('31.5%'), findsOneWidget);
    expect(repo.reads, 1);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(repo.reads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    expect(repo.reads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Unpaired monitor does not display simulated metrics', (
    tester,
  ) async {
    final repo = _FakeMonitor();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonitorScreen(
            repository: repo,
            onToggleTheme: () {},
            isDark: false,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Not paired'), findsOneWidget);
    expect(find.text('CPU utilization'), findsNothing);
    expect(find.text('Connect Windows PC'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
