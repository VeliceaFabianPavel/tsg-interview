import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/typography.dart';

/// Bars of comments per hour after the story was posted. The busiest hour
/// is drawn in the accent colour; the others in a quiet grey.
class ActivityChart extends StatelessWidget {
  const ActivityChart({super.key, required this.hourly, this.height = 96});

  final List<int> hourly;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final peak = hourly.isEmpty ? 0 : hourly.reduce(math.max);
    final summary = hourly.isEmpty || peak == 0
        ? 'No comments in the first day.'
        : 'Comments per hour over the first ${hourly.length} hours. Busiest: hour ${hourly.indexOf(peak) + 1}, with $peak comments.';
    return Semantics(
      label: summary,
      excludeSemantics: true,
      child: Column(
        children: [
          SizedBox(
            height: height,
            width: double.infinity,
            child: CustomPaint(
              painter: _BarsPainter(
                values: hourly,
                bar: palette.inkFaint.withValues(alpha: 0.55),
                peak: palette.accent,
                baseline: palette.line,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final label in ['posted', '6 h', '12 h', '18 h', '24 h'])
                Text(
                  label,
                  style: TextStyle(fontFamily: Fonts.mono, fontSize: 11, color: palette.inkMuted),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.bar,
    required this.peak,
    required this.baseline,
  });

  final List<int> values;
  final Color bar;
  final Color peak;
  final Color baseline;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = baseline
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height - 0.5), Offset(size.width, size.height - 0.5), line);
    if (values.isEmpty) return;
    final max = values.reduce(math.max);
    if (max == 0) return;

    final slot = size.width / values.length;
    final width = math.max(2.0, slot * 0.68);
    final peakIndex = values.indexOf(max);
    for (var i = 0; i < values.length; i++) {
      if (values[i] == 0) continue;
      final h = math.max(2.0, (values[i] / max) * (size.height - 4));
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(i * slot + (slot - width) / 2, size.height - 1 - h, width, h),
        topLeft: const Radius.circular(2),
        topRight: const Radius.circular(2),
      );
      canvas.drawRRect(rect, Paint()..color = i == peakIndex ? peak : bar);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.values != values || old.bar != bar || old.peak != peak || old.baseline != baseline;
}
