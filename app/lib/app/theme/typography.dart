import 'package:material_ui/material_ui.dart';

/// Font families bundled with the app (IBM Plex, SIL Open Font License).
///
/// They are shipped as assets instead of being downloaded at run time, so
/// the app makes no request to a font CDN and works offline.
abstract final class Fonts {
  /// Interface text: labels, buttons, metadata.
  static const sans = 'Plex Sans';

  /// Headlines and story titles.
  static const serif = 'Plex Serif';

  /// Figures: points, comment counts, ranks, times.
  static const mono = 'Plex Mono';
}

/// The type scale. Story titles are set in a serif so the list reads like
/// a newspaper column; everything around them is a quiet sans-serif.
TextTheme buildTextTheme({required Color ink, required Color muted}) {
  return TextTheme(
    displaySmall: TextStyle(
      fontFamily: Fonts.serif,
      fontSize: 34,
      height: 1.15,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.5,
      color: ink,
    ),
    headlineMedium: TextStyle(
      fontFamily: Fonts.serif,
      fontSize: 28,
      height: 1.2,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.3,
      color: ink,
    ),
    headlineSmall: TextStyle(
      fontFamily: Fonts.serif,
      fontSize: 23,
      height: 1.25,
      fontWeight: FontWeight.w500,
      color: ink,
    ),
    titleLarge: TextStyle(
      fontFamily: Fonts.serif,
      fontSize: 20,
      height: 1.3,
      fontWeight: FontWeight.w500,
      color: ink,
    ),
    titleMedium: TextStyle(
      fontFamily: Fonts.serif,
      fontSize: 17,
      height: 1.32,
      fontWeight: FontWeight.w500,
      color: ink,
    ),
    titleSmall: TextStyle(
      fontFamily: Fonts.sans,
      fontSize: 15,
      height: 1.35,
      fontWeight: FontWeight.w600,
      color: ink,
    ),
    bodyLarge: TextStyle(fontFamily: Fonts.sans, fontSize: 16, height: 1.5, color: ink),
    bodyMedium: TextStyle(fontFamily: Fonts.sans, fontSize: 14.5, height: 1.5, color: ink),
    bodySmall: TextStyle(fontFamily: Fonts.sans, fontSize: 13, height: 1.4, color: muted),
    labelLarge: TextStyle(
      fontFamily: Fonts.sans,
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: ink,
    ),
    labelMedium: TextStyle(
      fontFamily: Fonts.sans,
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: muted,
    ),
    labelSmall: TextStyle(fontFamily: Fonts.mono, fontSize: 12.5, color: muted),
  );
}
