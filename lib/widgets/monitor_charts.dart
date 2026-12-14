import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../cloud/monitor_history.dart';

class MonitorCharts extends StatelessWidget {
  final List<MonitorSample> samples;
  final bool online;
  const MonitorCharts({super.key, required this.samples, required this.online});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final latest = samples.isEmpty ? null : samples.last;
    final cpu = _Series('CPU', scheme.primary, (s) => s.cpu);
    final ram = _Series('RAM', scheme.tertiary, (s) => s.ram);
    final upload = _Series('Upload', scheme.primary, (s) => s.upload);
    final download = _Series('Download', scheme.tertiary, (s) => s.download);
    var networkMax = 1.0;
    for (final sample in samples) {
      networkMax = math.max(networkMax, sample.upload ?? 0.0);
      networkMax = math.max(networkMax, sample.download ?? 0.0);
    }
    // Round up to a power of two for a readable network scale.
    var networkScale = 1.0;
    while (networkScale < networkMax && networkScale < 1e18) {
      networkScale *= 2;
    }
    networkScale = math.max(networkMax, networkScale);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Live performance graphs', style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              online
                  ? 'Last 5 minutes of readings collected while this screen is open.'
                  : 'Paused / last known history — not live.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: online ? scheme.onSurfaceVariant : scheme.error,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${samples.length} distinct readings · ${latest == null ? 'Waiting for data' : 'Ending ${TimeOfDay.fromDateTime(latest.time.toLocal()).format(context)}'}',
              style: theme.textTheme.bodySmall,
            ),
            if (samples.length < 2)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Collecting readings. Trend lines appear after a second distinct sample.',
                ),
              ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final charts = [
                  _Chart(
                    title: 'CPU utilization',
                    samples: samples,
                    series: [cpu],
                    maximum: 100,
                    unit: '%',
                  ),
                  _Chart(
                    title: 'RAM utilization',
                    samples: samples,
                    series: [ram],
                    maximum: 100,
                    unit: '%',
                  ),
                ];
                if (constraints.maxWidth < 640) {
                  return Column(
                    children: [
                      charts.first,
                      const SizedBox(height: 16),
                      charts.last,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: charts.first),
                    const SizedBox(width: 16),
                    Expanded(child: charts.last),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            _Chart(
              title: 'Network activity',
              samples: samples,
              series: [upload, download],
              maximum: networkScale,
              unit: ' KiB/s',
            ),
            const SizedBox(height: 10),
            Text(
              'Gaps indicate missing readings. History is kept only in this screen, not stored in Supabase.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Series {
  final String name;
  final Color color;
  final double? Function(MonitorSample) value;
  const _Series(this.name, this.color, this.value);
}

class _Chart extends StatelessWidget {
  final String title, unit;
  final List<MonitorSample> samples;
  final List<_Series> series;
  final double maximum;
  const _Chart({
    required this.title,
    required this.samples,
    required this.series,
    required this.maximum,
    required this.unit,
  });

  String _value(double? value) => value == null
      ? 'Unavailable'
      : '${value.toStringAsFixed(unit == '%' ? 1 : 2)}$unit';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = series
        .map(
          (s) =>
              '${s.name}: ${_value(samples.isEmpty ? null : s.value(samples.last))}',
        )
        .join(', ');
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                for (final s in series)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, color: s.color, size: 10),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${s.name} ${_value(samples.isEmpty ? null : s.value(samples.last))}',
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${maximum.toStringAsFixed(0)}$unit',
              style: theme.textTheme.bodySmall,
            ),
            Semantics(
              label: '$title, $summary, scale zero to $maximum$unit',
              child: SizedBox(
                height: 110,
                width: double.infinity,
                child: CustomPaint(
                  painter: _HistoryPainter(
                    samples,
                    series,
                    maximum,
                    scheme.outlineVariant,
                  ),
                ),
              ),
            ),
            Text('0$unit', style: theme.textTheme.bodySmall),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('−5 min', style: theme.textTheme.bodySmall),
                Text('Latest reading', style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryPainter extends CustomPainter {
  final List<MonitorSample> samples;
  final List<_Series> series;
  final double maximum;
  final Color gridColor;
  _HistoryPainter(this.samples, this.series, this.maximum, this.gridColor);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (samples.isEmpty) return;
    final latest = samples.last.time;
    final start = latest.subtract(MonitorHistory.window);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final s in series) {
      final line = Paint()
        ..color = s.color
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      final dot = Paint()..color = s.color;
      Offset? previous;
      DateTime? previousTime;
      for (final sample in samples) {
        final value = s.value(sample);
        if (value == null || sample.time.isBefore(start)) {
          previous = null;
          previousTime = null;
          continue;
        }
        final x =
            (sample.time.difference(start).inMilliseconds /
                        MonitorHistory.window.inMilliseconds)
                    .clamp(0.0, 1.0)
                    .toDouble() *
                math.max(0.0, size.width - 6) +
            3;
        final y =
            (1 - (value / maximum).clamp(0.0, 1.0).toDouble()) *
                math.max(0.0, size.height - 6) +
            3;
        final point = Offset(x, y);
        if (previous != null &&
            previousTime != null &&
            sample.time.difference(previousTime) <= MonitorHistory.maxLineGap) {
          canvas.drawLine(previous, point, line);
        }
        canvas.drawCircle(point, 2.4, dot);
        previous = point;
        previousTime = sample.time;
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HistoryPainter oldDelegate) => true;
}
