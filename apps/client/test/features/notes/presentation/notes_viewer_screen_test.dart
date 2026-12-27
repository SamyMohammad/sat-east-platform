import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/notes/presentation/cubit/notes_viewer_cubit.dart';
import 'package:sat_east_client/features/notes/presentation/screens/notes_viewer_screen.dart';

import '../notes_fixtures.dart';

void main() {
  testWidgets('L-3: retry loads the PDF and mark failure keeps it visible', (
    tester,
  ) async {
    final pendingMark = Completer<Result<void>>();
    final repo = FakeNotesRepository()
      ..downloadResult = const Failure(AppError('network'))
      ..pendingMark = pendingMark.future;
    final cubit = NotesViewerCubit(repo);
    getIt.registerFactory<NotesViewerCubit>(() => cubit);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await getIt.unregister<NotesViewerCubit>();
    });
    var renders = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: NotesViewerScreen(
            topicId: 't1',
            assetId: 'a1',
            documentBuilder: (_, bytes) {
              renders++;
              return const Text('Memory PDF');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    repo.downloadResult = Success(Uint8List.fromList([1]));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Memory PDF'), findsOneWidget);
    pendingMark.complete(const Failure(AppError('network')));
    await tester.pumpAndSettle();
    expect(find.text('Memory PDF'), findsOneWidget);
    expect(
      find.text(
        "Your reading progress couldn't be saved. "
        'Reopen the notes to try again.',
      ),
      findsOneWidget,
    );
    expect(renders, 1);
  });
  for (final width in [360.0, 1280.0]) {
    testWidgets('SEC-12: no app overlay is drawn over the PDF at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.reset);
      final cubit = NotesViewerCubit(FakeNotesRepository());
      getIt.registerFactory<NotesViewerCubit>(() => cubit);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await getIt.unregister<NotesViewerCubit>();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: NotesViewerScreen(
              topicId: 't1',
              assetId: 'a1',
              documentBuilder: (_, bytes) => Text('PDF ${bytes.length} bytes'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('PDF 3 bytes'), findsOneWidget);
      // The stamp is inside the file now: nothing else is on top of it.
      expect(find.textContaining('\u00b7'), findsNothing);
      expect(find.byTooltip('Download'), findsNothing);
      expect(find.byTooltip('Print'), findsNothing);
      expect(find.byTooltip('Share'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('SEC-12: the screen loads by asset id', (tester) async {
    final repo = FakeNotesRepository();
    final cubit = NotesViewerCubit(repo);
    getIt.registerFactory<NotesViewerCubit>(() => cubit);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await getIt.unregister<NotesViewerCubit>();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NotesViewerScreen(
          topicId: 't1',
          assetId: 'a1',
          documentBuilder: (_, _) => const Text('PDF'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.downloads, ['a1']);
  });
  for (final (code, copy) in [
    ('device_revoked', 'This device was signed out. Sign in again.'),
    ('rate_limited', 'Too many tries. Wait a minute and retry.'),
    ('forbidden', 'Ask your teacher for access to open these notes.'),
    ('video_needed', "Watch the topic's video to open these notes."),
    (
      'topic_locked',
      "Pass the previous topic's quiz to open these notes.",
    ),
    ('access_expired', LearningCopy.expiredBody),
    (
      'not_enrolled',
      'Ask your teacher to enroll you in this course to open these notes.',
    ),
  ]) {
    testWidgets('SEC-12: $code shows its own message', (tester) async {
      final repo = FakeNotesRepository()
        ..downloadResult = Failure(AppError(code));
      final cubit = NotesViewerCubit(repo);
      getIt.registerFactory<NotesViewerCubit>(() => cubit);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await getIt.unregister<NotesViewerCubit>();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: NotesViewerScreen(
            topicId: 't1',
            assetId: 'a1',
            documentBuilder: (_, _) => const Text('PDF'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(copy), findsOneWidget);
      // ENT-12: a rule offers the way back, never a Retry that cannot help.
      final locked = !const {'device_revoked', 'rate_limited'}.contains(code);
      expect(
        find.text('Back to topic'),
        locked ? findsOneWidget : findsNothing,
      );
      expect(find.text('Retry'), locked ? findsNothing : findsOneWidget);
    });
  }
}
