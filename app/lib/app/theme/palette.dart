import 'package:material_ui/material_ui.dart';

/// The colour tokens of Dispatch.
///
/// The palette is deliberately small and editorial: warm paper, near-black
/// ink and a single burnt-orange accent used for actions and the favourite
/// mark. Widgets never hard-code colours; they read them from here through
/// [PaletteContext.palette], so light and dark themes stay consistent.
@immutable
class DispatchPalette extends ThemeExtension<DispatchPalette> {
  const DispatchPalette({
    required this.paper,
    required this.surface,
    required this.raised,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.accentWash,
    required this.success,
    required this.danger,
    required this.dangerWash,
  });

  /// Page background.
  final Color paper;

  /// Background of sheets, dialogs and text fields.
  final Color surface;

  /// Slightly darker than [paper]: grouped sections, bars of a chart.
  final Color raised;

  /// Primary text.
  final Color ink;

  /// Secondary text: metadata, captions.
  final Color inkMuted;

  /// Tertiary text and disabled icons.
  final Color inkFaint;

  /// Hairlines between rows and around fields.
  final Color line;

  /// The single accent: primary buttons, links, the favourite mark.
  final Color accent;

  /// Text and icons drawn on top of [accent].
  final Color onAccent;

  /// A very light tint of [accent] for highlighted rows.
  final Color accentWash;

  /// Confirmation messages.
  final Color success;

  /// Errors and destructive actions.
  final Color danger;

  /// Background of an error message.
  final Color dangerWash;

  static const light = DispatchPalette(
    paper: Color(0xFFF6F4EF),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFECE9E1),
    ink: Color(0xFF1A1916),
    inkMuted: Color(0xFF5E5A52),
    inkFaint: Color(0xFF8F8A81),
    line: Color(0xFFE0DCD2),
    accent: Color(0xFFB23A0A),
    onAccent: Color(0xFFFFFFFF),
    accentWash: Color(0xFFF8E9DF),
    success: Color(0xFF2E6A4E),
    danger: Color(0xFFB42318),
    dangerWash: Color(0xFFFBEAE8),
  );

  static const dark = DispatchPalette(
    paper: Color(0xFF131210),
    surface: Color(0xFF1C1B18),
    raised: Color(0xFF26241F),
    ink: Color(0xFFEDEAE3),
    inkMuted: Color(0xFFA9A49A),
    inkFaint: Color(0xFF77736A),
    line: Color(0xFF2E2C27),
    accent: Color(0xFFEF7D45),
    onAccent: Color(0xFF1A0E07),
    accentWash: Color(0xFF2E1E14),
    success: Color(0xFF6CC39A),
    danger: Color(0xFFF2877D),
    dangerWash: Color(0xFF3A1D1A),
  );

  @override
  DispatchPalette copyWith({
    Color? paper,
    Color? surface,
    Color? raised,
    Color? ink,
    Color? inkMuted,
    Color? inkFaint,
    Color? line,
    Color? accent,
    Color? onAccent,
    Color? accentWash,
    Color? success,
    Color? danger,
    Color? dangerWash,
  }) {
    return DispatchPalette(
      paper: paper ?? this.paper,
      surface: surface ?? this.surface,
      raised: raised ?? this.raised,
      ink: ink ?? this.ink,
      inkMuted: inkMuted ?? this.inkMuted,
      inkFaint: inkFaint ?? this.inkFaint,
      line: line ?? this.line,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentWash: accentWash ?? this.accentWash,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      dangerWash: dangerWash ?? this.dangerWash,
    );
  }

  @override
  DispatchPalette lerp(ThemeExtension<DispatchPalette>? other, double t) {
    if (other is! DispatchPalette) return this;
    return DispatchPalette(
      paper: Color.lerp(paper, other.paper, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      inkFaint: Color.lerp(inkFaint, other.inkFaint, t)!,
      line: Color.lerp(line, other.line, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentWash: Color.lerp(accentWash, other.accentWash, t)!,
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerWash: Color.lerp(dangerWash, other.dangerWash, t)!,
    );
  }
}

/// Shorthand: `context.palette.accent`.
extension PaletteContext on BuildContext {
  DispatchPalette get palette =>
      Theme.of(this).extension<DispatchPalette>() ?? DispatchPalette.light;
}
