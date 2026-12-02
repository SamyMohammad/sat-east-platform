import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_type.dart';

double _ratio(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
}

void main() {
  for (final (name, colors) in [
    ('light', AppColors.light),
    ('dark', AppColors.dark),
  ]) {
    test('uplift: band text meets AA on the band ($name)', () {
      expect(_ratio(colors.bandInk, colors.band), greaterThanOrEqualTo(4.5));
      expect(_ratio(colors.bandInk2, colors.band), greaterThanOrEqualTo(4.5));
      expect(
        _ratio(colors.bandAccent, colors.band),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('uplift: rail meets 3:1 on the ground ($name)', () {
      expect(_ratio(colors.rail, colors.background), greaterThanOrEqualTo(3));
    });

    test('uplift: grids and glow are translucent ($name)', () {
      for (final c in [colors.bandGrid, colors.bandGlow, colors.tintGrid]) {
        expect(c.a, inExclusiveRange(0, 1));
      }
    });
  }

  test('uplift: band is the same navy in both themes', () {
    expect(AppColors.light.band, AppColors.dark.band);
    expect(AppColors.light.bandAccent, AppColors.dark.bandAccent);
  });

  test('uplift: colour roles survive copyWith and lerp', () {
    final copy = AppColors.light.copyWith(band: const Color(0xFF000000));
    expect(copy.band, const Color(0xFF000000));
    expect(copy.rail, AppColors.light.rail);
    final mid = AppColors.light.lerp(AppColors.dark, 1);
    expect(mid.bandInk, AppColors.dark.bandInk);
    expect(mid.rail, AppColors.dark.rail);
  });

  test('uplift: Domine ramp is display-only, sized per DESIGN.md', () {
    expect(AppFonts.display, 'Domine');
    for (final style in [
      AppType.displayHero,
      AppType.pageTitle,
      AppType.pageTitleDesktop,
      AppType.section,
      AppType.numeralLarge,
      AppType.numeralMedium,
      AppType.numeralSmall,
      AppType.discLabel,
    ]) {
      expect(style.fontFamily, 'Domine');
      expect(style.fontWeight, FontWeight.w700);
      expect(style.fontVariations, contains(const FontVariation('wght', 700)));
    }
    expect(
      [
        AppType.displayHero.fontSize,
        AppType.pageTitle.fontSize,
        AppType.pageTitleDesktop.fontSize,
        AppType.section.fontSize,
        AppType.numeralLarge.fontSize,
        AppType.numeralMedium.fontSize,
        AppType.numeralSmall.fontSize,
      ],
      [44, 32, 40, 22, 56, 36, 26],
    );
    // The app text theme stays Lexend.
    expect(AppType.textTheme().bodyLarge!.fontFamily, isNull);
  });
}
