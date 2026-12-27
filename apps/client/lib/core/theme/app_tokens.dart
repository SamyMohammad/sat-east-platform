abstract final class AppSpace {
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s8 = 32;
  static const double s12 = 48;
  static const double s16 = 64;
}

abstract final class AppRadius {
  static const double none = 0;
  static const double control = 10;
  static const double card = 12;
  static const double choice = card;
  static const double overlay = 16;
  static const double pill = 999;
}

abstract final class AppTracking {
  static const double caps = 0.96;
}

abstract final class AppStroke {
  static const double thin = 1;
  static const double badge = 1.5;
  static const double current = 2.5;
  static const double strong = 2;
  static const double strike = 1.5;
  static const double focusRing = 3;
  static const double focusGap = 2;
  static const double dash = 4;
  static const double dashGap = 3;

  /// Solid stroke of the rising curve.
  static const double curve = 3;
}

abstract final class AppOpacity {
  /// Text of a crossed-out choice.
  static const double eliminated = 0.6;
  static const double focusWash = 0.12;
}

abstract final class AppSize {
  static const double touchTarget = 48;

  /// Min width of the practice dock's primary button on desktop.
  static const double dockPrimaryMinWidth = 180;

  /// Choice tile min height, SPR field height, keypad key height.
  static const double largeControl = 56;
  static const double choiceBadge = 30;
  static const double sprInputWidth = 200;
  static const double sprPreviewWidth = 128;
  static const double iconSmall = 20;
  static const double iconTile = 40;
  static const double illustration = 200;
  static const double iconStatus = 18;
  static const double spinner = 20;
  static const double progressThickness = 6;
  static const double progressSegmentGap = 4;
  static const double headerProgress = 360;
  static const double statusIcon = 32;
  static const double chipVisual = 32;
  static const double dialogWidth = 400;

  /// Max width of the sign-in / sign-up / device-gate card.
  static const double authCard = 400;

  /// From this width the auth screens show the welcome pane beside the form.
  static const double authWide = 960;
  static const double skeletonLabel = 12;
  static const double skeletonBody = 20;
  static const double skeletonLabelFraction = 0.3;
  static const double skeletonLongFraction = 0.85;
  static const double skeletonShortFraction = 0.6;
  static const double readingColumn = 680;
  static const double questionColumn = 720;
  static const double shellRail = 80;
  static const double shellSidebar = 232;
  static const double shellCompactHeader = 56;
  static const double shellMediumHeader = 64;
  static const double shellExpandedHeader = 64;
  static const double shellCompactMonogram = 32;
  static const double shellMonogram = 40;
  static const double shellNavigation = 80;
  static const double blockMathMinHeight = 64;
  static const double footerHeight = 72;
  static const double marginNote = 300;
  static const double navigatorPanel = 280;
  static const double galleryPicker = 280;
  static const double navigatorPopover = 456;
  static const int navigatorSheetColumns = 6;
  static const int navigatorPopoverColumns = 7;
  static const double navigatorCell = 48;
  static const double navigatorUnderlineWidth = 20;
  static const double navigatorUnderlineHeight = 3;
  static const double legendSwatch = 16;
  static const double submitChipMinWidth = 56;
  static const double examBarCompact = 56;
  static const double examBarWide = 76;
  static const double examBudgetCompact = 96;
  static const double examBudgetWide = 200;
  static const double examBudgetThinThickness = 3;
  static const double examToggleHeight = 40;
  static const double examTimerButtonHeight = 32;
  static const double examQuestionBadge = 32;
  static const double warningBannerMinHeight = 56;

  /// Navy band: graph-paper cell, glow diameter, and the glow centre's
  /// distance from the right edge.
  static const double bandGrid = 48;
  static const double bandGlow = 560;
  static const double bandGlowInset = 100;

  /// Path rail: topic disc, its soft outer ring, and the rail thickness.
  static const double pathDisc = 40;
  static const double pathDiscHalo = 6;
  static const double railWidth = 2;

  /// Page head (course map, skills): width at which the page splits into
  /// two columns, and the course map progress column's width there.
  static const double pageHeadSplit = 900;
  static const double pageHeadProgress = 280;

  /// Widest content of a two-column page (skills on desktop).
  static const double wideColumn = 1120;

  /// Height of a segment in the current topic's mini step bar.
  static const double miniStep = 4;

  /// Topic step tile: the done / locked badge on its corner and its glyph.
  static const double stepBadge = 18;
  static const double stepBadgeIcon = 11;

  /// Unlock celebration artboard (matches the Lottie composition).
  static const double unlockWidth = 184;
  static const double unlockHeight = 150;

  /// Unlock celebration width on the quiz-pass band at 1024px and wider.
  static const double unlockWidthWide = 240;

  /// Course builder: the detail panel's width range beside the tree (it
  /// takes what the tree leaves above [builderTreeWide], within the range),
  /// one step cell, the status column, the tree width below which the five
  /// step cells collapse into a text meter, and the window height below which
  /// the whole page scrolls instead of the tree and panel separately.
  static const double builderPanelMin = 300;
  static const double builderPanel = 400;
  static const double builderTreeWide = 680;
  static const double builderStepCell = 68;
  static const double builderStatus = 80;

  /// Checklist width from which a panel step puts its action at the row's
  /// end instead of under the note.
  static const double builderStepInline = 320;
  static const double builderMeterBelow = 640;
  static const double builderSplitMinHeight = 600;

  /// Window height below which the quiz result drops its illustration and
  /// compacts the pass band, so the actions stay in view.
  static const double shortWindow = 800;

  /// Pass-band visual width on a short window.
  static const double unlockWidthShort = 80;

  /// Mock reference sheet: the side panel, the window width from which it
  /// opens beside the question, the dialog below that, and the content width
  /// from which the formulas take two columns.
  static const double referencePanel = 360;
  static const double referencePanelFrom = 1000;
  static const double referenceDialog = 640;
  static const double referenceTwoColumns = 520;
}

enum AppLayout {
  compact,
  medium,
  expanded;

  /// Content width from which a master-detail screen shows both panes; below
  /// it the detail opens as its own page.
  static const double splitPane = 840;

  double get gutter => switch (this) {
    compact => AppSpace.s4,
    medium => AppSpace.s6,
    expanded => AppSpace.s8,
  };

  static AppLayout forWidth(double width) {
    if (width <= 600) return compact;
    if (width < 1024) return medium;
    return expanded;
  }
}
