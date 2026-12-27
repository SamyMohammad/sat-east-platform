import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/notes/presentation/widgets/notes_document.dart';

void main() {
  testWidgets('SEC-02: memory viewer isolates assets and disables selection', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const SizedBox()),
    );
    final context = tester.element(find.byType(SizedBox));
    final viewer =
        buildNotesDocument(
              context,
              Uint8List.fromList([1]),
              sourceName: 't1/a1.pdf',
            )
            as PdfViewer;
    final other =
        buildNotesDocument(
              context,
              Uint8List.fromList([2]),
              sourceName: 't1/a2.pdf',
            )
            as PdfViewer;
    expect(viewer.documentRef.key.sourceName, 't1/a1.pdf');
    expect(viewer.documentRef.key, isNot(other.documentRef.key));
    expect(viewer.params.textSelectionParams?.enabled, isFalse);
    // Only the page number is drawn: the student's stamp is inside the file.
    expect(viewer.params.pageOverlaysBuilder, isNotNull);
  });

  testWidgets('LRN-02: the wheel moves a full notch and keys reach the pages', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const SizedBox()),
    );
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final viewer =
        buildNotesDocument(
              tester.element(find.byType(SizedBox)),
              Uint8List.fromList([1]),
              sourceName: 't1/a1.pdf',
              focusNode: focus,
            )
            as PdfViewer;

    expect(viewer.params.scrollByMouseWheel, 1);
    expect(viewer.params.keyHandlerParams.autofocus, isTrue);
    expect(viewer.params.keyHandlerParams.focusNode, focus);
    expect(viewer.params.sizeDelegateProvider, isNotNull);
  });
}
