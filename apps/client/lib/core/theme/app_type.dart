import 'package:flutter/material.dart';

abstract final class AppFonts {
  static const String sans = 'Lexend';

  /// Display moments only (ADR-010): hero, page titles, section heads and
  /// big numerals. Never body, labels or QuestionView.
  static const String display = 'Domine';
}

abstract final class AppType {
  static const double mathScale = 1.21;

  /// Form field label above the value.
  static const double fieldLabelSize = 13;

  static const TextStyle stem = TextStyle(
    fontFamily: AppFonts.sans,
    fontSize: 22,
    height: 1.5,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.22,
  );
  static const TextStyle stemCompact = TextStyle(
    fontFamily: AppFonts.sans,
    fontSize: 19,
    height: 1.5,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.19,
  );
  static const TextStyle count = TextStyle(
    fontFamily: AppFonts.sans,
    fontSize: 13,
    height: 20 / 13,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  static const TextStyle timer = TextStyle(
    fontFamily: AppFonts.sans,
    fontSize: 20,
    height: 24 / 20,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  // Domine display ramp (ADR-010). The variable font needs the weight axis
  // set explicitly, so every style carries both fontWeight and the variation.
  static const List<FontVariation> _domineBold = [FontVariation('wght', 700)];

  /// Home hero heading, 44px. Phones scale it down to a 28px floor.
  static const TextStyle displayHero = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 44,
    height: 1.1,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    letterSpacing: -0.88,
  );

  /// Page title (course map, skills, quiz result), 32px on phones.
  static const TextStyle pageTitle = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 32,
    height: 1.15,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    letterSpacing: -0.64,
  );

  /// Page title at 1024px and wider, 40px.
  static const TextStyle pageTitleDesktop = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 40,
    height: 1.15,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    letterSpacing: -0.8,
  );

  /// Section head on the course map and skills, 22px.
  static const TextStyle section = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 22,
    height: 1.25,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    letterSpacing: -0.22,
  );

  static const List<FontFeature> _numeralFeatures = [
    FontFeature.tabularFigures(),
    FontFeature.liningFigures(),
  ];

  /// Big numeral, 56px (quiz score).
  static const TextStyle numeralLarge = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 56,
    height: 1,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    fontFeatures: _numeralFeatures,
  );

  /// Medium numeral, 36px (weekly mastery).
  static const TextStyle numeralMedium = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 36,
    height: 1.1,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    fontFeatures: _numeralFeatures,
  );

  /// Small numeral, 26px.
  static const TextStyle numeralSmall = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 26,
    height: 1.1,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    fontFeatures: _numeralFeatures,
  );

  /// Numeral inside a list row (skill score, missed count), 18px.
  static const TextStyle numeralRow = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 18,
    height: 1,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    fontFeatures: _numeralFeatures,
  );

  /// Topic number inside a 40px path-rail disc, 14px.
  static const TextStyle discLabel = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 14,
    height: 1,
    fontWeight: FontWeight.w700,
    fontVariations: _domineBold,
    fontFeatures: _numeralFeatures,
  );

  static TextTheme textTheme() => const TextTheme(
    displayLarge: TextStyle(
      fontSize: 57,
      height: 64 / 57,
      fontWeight: FontWeight.w400,
    ),
    displayMedium: TextStyle(
      fontSize: 45,
      height: 52 / 45,
      fontWeight: FontWeight.w400,
    ),
    displaySmall: TextStyle(
      fontSize: 36,
      height: 44 / 36,
      fontWeight: FontWeight.w400,
    ),
    headlineLarge: TextStyle(
      fontSize: 32,
      height: 40 / 32,
      fontWeight: FontWeight.w600,
    ),
    headlineMedium: TextStyle(
      fontSize: 28,
      height: 36 / 28,
      fontWeight: FontWeight.w600,
    ),
    headlineSmall: TextStyle(
      fontSize: 24,
      height: 32 / 24,
      fontWeight: FontWeight.w600,
    ),
    titleLarge: TextStyle(
      fontSize: 22,
      height: 30 / 22,
      fontWeight: FontWeight.w600,
    ),
    titleMedium: TextStyle(
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w600,
    ),
    titleSmall: TextStyle(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w600,
    ),
    bodyLarge: TextStyle(
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w400,
    ),
    bodyMedium: TextStyle(
      fontSize: 15,
      height: 24 / 15,
      fontWeight: FontWeight.w400,
    ),
    bodySmall: TextStyle(
      fontSize: 13,
      height: 20 / 13,
      fontWeight: FontWeight.w400,
    ),
    labelLarge: TextStyle(
      fontSize: 13,
      height: 20 / 13,
      fontWeight: FontWeight.w600,
    ),
    labelMedium: TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w600,
    ),
    labelSmall: TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w600,
    ),
  );
}
