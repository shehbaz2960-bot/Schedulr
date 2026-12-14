import 'package:flutter/material.dart';

import '../data/scheduler.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';

Color processTimelineColor(String id) {
  const colors = [
    AppTheme.primary,
    Color(0xFF0EA5E9),
    Color(0xFFF97316),
    Color(0xFFEC4899),
    Color(0xFF6366F1),
    Color(0xFF22C55E),
  ];
  final number =
      int.tryParse(RegExp(r'\d+').firstMatch(id)?.group(0) ?? '') ?? 1;
  if (number >= 1 && number <= colors.length) return colors[number - 1];
  return HSLColor.fromAHSL(
    1,
    ((number * 137.508) % 360).toDouble(),
    0.65,
    0.48,
  ).toColor();
}

/// Scrollable timeline with a constant scale: every simulated ms is 52 px.
/// Future segments are hidden in live mode. The active segment is an outline
/// with a progressively filled interior, so elapsed and planned work differ.
class InteractiveGantt extends StatefulWidget {
  final SchedulingResult result;
  final int time;
  final VoidCallback onInspect;

  const InteractiveGantt({
    super.key,
    required this.result,
    required this.time,
    required this.onInspect,
  });

  @override
  State<InteractiveGantt> createState() => _InteractiveGanttState();
}

class _InteractiveGanttState extends State<InteractiveGantt> {
  final _scroll = ScrollController();
  bool _showFull = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _inspect(GanttSegment segment) {
    widget.onInspect();
    final idle = segment.processId == Scheduler.idleProcessId;
    final elapsed = (widget.time - segment.start).clamp(
      0,
      segment.end - segment.start,
    );
    final status = widget.time >= segment.end
        ? 'Completed'
        : widget.time < segment.start
        ? 'Not started'
        : 'Current interval';
    String? name;
    for (final metric in widget.result.metrics) {
      if (metric.process.id == segment.processId) {
        name = metric.process.name;
        break;
      }
    }
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          idle ? 'CPU idle' : '${segment.processId} · ${name ?? 'Process'}',
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Scheduled start: ${segment.start} ms'),
              Text('Scheduled end: ${segment.end} ms'),
              Text('Duration: ${segment.end - segment.start} ms'),
              Text('Elapsed in interval: $elapsed ms'),
              Text('Status: $status'),
              if (idle) const Text('No arrived process is ready to execute.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final segments = widget.result.segments;
    final time = widget.time;
    final count = _showFull
        ? segments.length
        : segments.takeWhile((segment) => segment.start <= time).length;
    var busy = 0;
    for (final segment in segments) {
      if (segment.start >= time) break;
      if (segment.processId != Scheduler.idleProcessId) {
        busy += (time - segment.start)
            .clamp(0, segment.end - segment.start)
            .toInt();
      }
    }
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: const Text('Live timeline'),
                selected: !_showFull,
                onSelected: (_) => setState(() => _showFull = false),
              ),
              ChoiceChip(
                label: const Text('Full schedule'),
                selected: _showFull,
                onSelected: (_) => setState(() => _showFull = true),
              ),
              Text('$time / ${widget.result.totalTime} ms elapsed'),
            ],
          ),
          const SizedBox(height: 12),
          if (count == 0)
            const Text('No timeline available.')
          else
            SizedBox(
              // Reserve space for the bar, two bounded label rows and scrollbar.
              height: 124,
              child: Scrollbar(
                controller: _scroll,
                thumbVisibility: true,
                child: ListView.builder(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 14),
                  itemCount: count,
                  itemBuilder: (context, index) {
                    final segment = segments[index];
                    final duration = segment.end - segment.start;
                    final fraction =
                        (time - segment.start).clamp(0, duration) / duration;
                    final active = segment.start <= time && time < segment.end;
                    final color = segment.processId == Scheduler.idleProcessId
                        ? theme.colorScheme.onSurfaceVariant
                        : processTimelineColor(segment.processId);
                    return SizedBox(
                      key: ValueKey('gantt-segment-$index'),
                      width: duration * 52.0,
                      child: Tooltip(
                        message:
                            '${segment.processId}: ${segment.start}–${segment.end} ms',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _inspect(segment),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  height: 58,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.07),
                                    border: Border.all(
                                      color: active
                                          ? theme.colorScheme.onSurface
                                          : color.withValues(alpha: 0.65),
                                      width: active ? 2 : 1,
                                    ),
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: FractionallySizedBox(
                                          widthFactor: fraction,
                                          heightFactor: 1,
                                          child: ColoredBox(
                                            key: ValueKey('gantt-fill-$index'),
                                            color: color.withValues(
                                              alpha: 0.42,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              segment.processId,
                                              style: theme.textTheme.labelLarge
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                SizedBox(
                                  height: 20,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '${segment.start}',
                                            style: theme.textTheme.labelSmall,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 3),
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerRight,
                                          child: Text(
                                            '${segment.end}',
                                            style: theme.textTheme.labelSmall,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (active)
                                  SizedBox(
                                    height: 20,
                                    width: double.infinity,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        'Active',
                                        maxLines: 1,
                                        softWrap: false,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text('Elapsed CPU: $busy ms busy · ${time - busy} ms idle'),
          const SizedBox(height: 4),
          Text(
            'Filled = elapsed; outlined = planned; bold border = active interval. Scroll horizontally to inspect later blocks. Width is proportional to duration.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
