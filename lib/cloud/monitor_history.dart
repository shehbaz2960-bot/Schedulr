/// A bounded, in-memory history of distinct server-timestamped snapshots.
class MonitorSample {
  final DateTime time;
  final double? cpu, ram, upload, download;

  const MonitorSample({
    required this.time,
    this.cpu,
    this.ram,
    this.upload,
    this.download,
  });

  factory MonitorSample.fromSnapshot(
    DateTime time,
    Map<String, dynamic> snapshot,
  ) {
    double? read(String key, {bool percentage = false, double divisor = 1}) {
      final raw = snapshot[key];
      if (raw is! num ||
          !raw.isFinite ||
          raw < 0 ||
          (percentage && raw > 100)) {
        return null;
      }
      return raw.toDouble() / divisor;
    }

    return MonitorSample(
      time: time.toUtc(),
      cpu: read('cpu_percent', percentage: true),
      ram: read('memory_percent', percentage: true),
      upload: read('network_upload_bytes_per_sec', divisor: 1024),
      download: read('network_download_bytes_per_sec', divisor: 1024),
    );
  }
}

class MonitorHistory {
  static const window = Duration(minutes: 5);
  static const maxSamples = 90;
  static const maxLineGap = Duration(seconds: 15);
  final List<MonitorSample> _samples = [];
  List<MonitorSample> get samples => List.unmodifiable(_samples);

  void add(MonitorSample sample) {
    if (_samples.isNotEmpty && !sample.time.isAfter(_samples.last.time)) {
      return; // A repeated or older poll is not a new measurement.
    }
    _samples.add(sample);
    final cutoff = sample.time.subtract(window);
    _samples.removeWhere((point) => point.time.isBefore(cutoff));
    if (_samples.length > maxSamples) {
      _samples.removeRange(0, _samples.length - maxSamples);
    }
  }

  void clear() => _samples.clear();
}
