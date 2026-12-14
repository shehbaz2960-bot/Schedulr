import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/cloud/monitoring.dart';
import 'package:schedulr/screens/device_pairing_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeMonitoringRepository implements MonitoringRepository {
  String? requestedName;
  MonitorDevice? device;
  bool pairOnNextRead = false;

  @override
  SupabaseClient get client => throw UnsupportedError('No network in tests');

  @override
  String get userId => 'pairing-test-user';

  @override
  Future<DevicePairingCode> createPairingCode({
    required String deviceName,
  }) async {
    requestedName = deviceName;
    return DevicePairingCode(
      code: 'ABCDEF1234567890',
      deviceName: deviceName,
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    );
  }

  @override
  Future<MonitorDevice?> load() async {
    if (pairOnNextRead && requestedName != null) {
      device = MonitorDevice(
        name: requestedName!,
        connected: true,
        pairedAt: DateTime.now(),
      );
      pairOnNextRead = false;
    }
    return device;
  }

  @override
  Future<void> disconnect() async {
    device = null;
  }
}

void main() {
  test('Pairing code is displayed in four groups', () {
    final code = DevicePairingCode(
      code: 'ABCDEF1234567890',
      deviceName: 'My PC',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    );
    expect(code.formattedCode, 'ABCD-EF12-3456-7890');
  });

  testWidgets('Pairing wizard generates and displays a one-time code', (
    tester,
  ) async {
    final repository = _FakeMonitoringRepository();
    await tester.pumpWidget(
      MaterialApp(home: DevicePairingScreen(repository: repository)),
    );

    await tester.enterText(
      find.byKey(const Key('pairingDeviceNameField')),
      'Junaid PC',
    );
    await tester.tap(find.byKey(const Key('generatePairingCodeButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.requestedName, 'Junaid PC');
    expect(find.text('ABCD-EF12-3456-7890'), findsOneWidget);
   expect(
  find.text('Your one-time pairing code'),
  findsOneWidget,
);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Pairing wizard detects when the Windows agent redeems the code',
    (tester) async {
      final repository = _FakeMonitoringRepository()..pairOnNextRead = true;
      await tester.pumpWidget(
        MaterialApp(home: DevicePairingScreen(repository: repository)),
      );

      await tester.enterText(
        find.byKey(const Key('pairingDeviceNameField')),
        'Test PC',
      );
      await tester.tap(find.byKey(const Key('generatePairingCodeButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(find.text('Computer paired successfully'), findsOneWidget);
      expect(find.text('Device paired'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
