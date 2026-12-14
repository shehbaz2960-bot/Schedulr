import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/cloud/monitor_history.dart';

void main() {
  final start = DateTime.utc(2026, 1, 1);
  MonitorSample point(int seconds) =>
      MonitorSample(time: start.add(Duration(seconds: seconds)), cpu: 20);

  test(
    'Reads only valid numeric metrics and converts network bytes to KiB',
    () {
      final sample = MonitorSample.fromSnapshot(start, {
        'cpu_percent': 42.5,
        'memory_percent': 101,
        'network_upload_bytes_per_sec': 2048,
        'network_download_bytes_per_sec': -2,
      });
      expect(sample.cpu, 42.5);
      expect(sample.ram, isNull);
      expect(sample.upload, 2.0);
      expect(sample.download, isNull);
    },
  );
  test('Repeated and out-of-order snapshots are ignored', () {
    final history = MonitorHistory()
      ..add(point(5))
      ..add(point(5))
      ..add(point(4))
      ..add(point(10));
    expect(history.samples.map((s) => s.time), [point(5).time, point(10).time]);
  });
  test('History is bounded to a rolling five minutes and a sample limit', () {
    final history = MonitorHistory();
    for (var i = 0; i <= 400; i++) {
      history.add(point(i));
    }
    expect(history.samples.length, MonitorHistory.maxSamples);
    expect(history.samples.last.time, point(400).time);
    history.add(point(710));
    expect(history.samples.length, 1);
  });
  test('Disconnection can clear all history', () {
    final history = MonitorHistory()..add(point(1));
    history.clear();
    expect(history.samples, isEmpty);
  });
}
