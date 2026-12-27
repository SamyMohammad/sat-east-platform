import 'dart:math' as math;

/// Widest a page opens on a wide window, in logical pixels.
const double notesOpeningPageWidth = 800;

const double _zoomStep = 1.25;

/// Page Down and Space keep a tenth of the last view on screen.
const double _scrollShare = 0.9;

/// Zoom at which a page plus its margins fills [viewWidth]. The margin is in
/// page units and scales with the page, as the viewer lays it out.
double notesFitWidthZoom({
  required double viewWidth,
  required double pageWidth,
  required double margin,
}) => viewWidth / (pageWidth + margin * 2);

/// Zoom at which one whole page fits the view.
double notesFitPageZoom({
  required double viewWidth,
  required double viewHeight,
  required double pageWidth,
  required double pageHeight,
  required double margin,
}) => math.min(
  notesFitWidthZoom(viewWidth: viewWidth, pageWidth: pageWidth, margin: margin),
  viewHeight / (pageHeight + margin * 2),
);

/// Fit width, but no wider than [notesOpeningPageWidth].
double notesOpeningZoom({
  required double viewWidth,
  required double pageWidth,
  required double margin,
}) => math.min(
  notesFitWidthZoom(viewWidth: viewWidth, pageWidth: pageWidth, margin: margin),
  notesOpeningPageWidth / pageWidth,
);

/// The next zoom level in or out, kept inside the viewer's limits. A page
/// already past a limit never moves the other way.
double notesSteppedZoom({
  required double current,
  required bool zoomIn,
  required double min,
  required double max,
}) => zoomIn
    ? math.max(current, math.min(current * _zoomStep, max))
    : math.min(current, math.max(current / _zoomStep, min));

/// How far one page key moves, in the same unit as [visibleHeight].
double notesScrollStep(double visibleHeight) => visibleHeight * _scrollShare;
