import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/notes/presentation/widgets/notes_document.dart';
import 'package:sat_east_client/features/notes/presentation/widgets/notes_geometry.dart';

void main() {
  test('LRN-02: a wide window opens the page at 800 px', () {
    final zoom = notesOpeningZoom(viewWidth: 1232, pageWidth: 600, margin: 16);
    expect(zoom * 600, closeTo(800, 0.001));
  });

  test('LRN-02: a narrow window opens the page at fit width', () {
    final zoom = notesOpeningZoom(viewWidth: 360, pageWidth: 600, margin: 16);
    expect(zoom * 600, closeTo(360 / 632 * 600, 0.001));
  });

  test('LRN-02: fit page shows the whole height', () {
    final zoom = notesFitPageZoom(
      viewWidth: 1200,
      viewHeight: 632,
      pageWidth: 600,
      pageHeight: 800,
      margin: 16,
    );
    expect(zoom * 800, closeTo(632 / 832 * 800, 0.001));
  });

  test('LRN-02: zoom steps stay inside the limits', () {
    expect(notesSteppedZoom(current: 1, zoomIn: true, min: 0.5, max: 8), 1.25);
    expect(notesSteppedZoom(current: 1, zoomIn: false, min: 0.9, max: 8), 0.9);
  });

  test('LRN-02: zoom out below the minimum does not enlarge', () {
    expect(
      notesSteppedZoom(current: 0.4, zoomIn: false, min: 0.5, max: 8),
      0.4,
    );
  });

  test('LRN-02: a page key moves 90 percent of the visible height', () {
    expect(notesScrollStep(500), 450);
  });

  test('LRN-02: Page Down, Page Up and Space move by a screen', () {
    int? direction(LogicalKeyboardKey key, {bool shift = false}) =>
        notesPageKeyDirection(key, shift: shift);

    expect(direction(LogicalKeyboardKey.pageDown), 1);
    expect(direction(LogicalKeyboardKey.pageUp), -1);
    expect(direction(LogicalKeyboardKey.space), 1);
    expect(direction(LogicalKeyboardKey.space, shift: true), -1);
    expect(direction(LogicalKeyboardKey.home), isNull);
  });

  test('SEC-02: select all and copy keys are swallowed', () {
    expect(notesBlocksKey(LogicalKeyboardKey.keyC, command: true), isTrue);
    expect(notesBlocksKey(LogicalKeyboardKey.keyA, command: true), isTrue);
    expect(notesBlocksKey(LogicalKeyboardKey.keyC, command: false), isFalse);
    expect(notesBlocksKey(LogicalKeyboardKey.equal, command: true), isFalse);
  });
}
