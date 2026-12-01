import 'package:material_ui/material_ui.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/typography.dart';

/// "Dispatch", set in the serif, beside a short accent rule.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 26});

  /// Font size of the name; the rule scales with it.
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      label: 'Dispatch',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(width: size * 0.16, height: size, color: palette.accent),
          SizedBox(width: size * 0.38),
          Text(
            'Dispatch',
            style: TextStyle(
              fontFamily: Fonts.serif,
              fontSize: size,
              fontWeight: FontWeight.w600,
              color: palette.ink,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}
