import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_cache_boxes.dart';

import '../notes_fixtures.dart';

void main() {
  late Directory dir;
  late RecordingReporter reporter;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('notes_cache_boxes_test');
    Hive.init(dir.path);
    reporter = RecordingReporter();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('SEC-12: the current boxes are new names', () {
    expect(notesPdfBoxName, 'notes_pdf_v2');
    expect(notesPdfIndexBoxName, 'notes_pdf_index_v2');
    expect(legacyNotesBoxNames, ['notes_pdf', 'notes_pdf_index']);
  });

  test('SEC-12: the old boxes with clean copies are deleted', () async {
    final bytes = await Hive.openLazyBox<Uint8List>('notes_pdf');
    await bytes.put('u1:t1/a1.pdf', Uint8List.fromList([1, 2, 3]));
    final index = await Hive.openBox<String>('notes_pdf_index');
    await index.put('u1:t1/a1.pdf', '{}');
    await Hive.close();
    final other = await Hive.openBox<String>('notes_pdf_v2');
    await other.put('k', 'kept');
    await other.close();
    expect(await Hive.boxExists('notes_pdf'), isTrue);

    await deleteLegacyNotesBoxes(reporter);

    expect(await Hive.boxExists('notes_pdf'), isFalse);
    expect(await Hive.boxExists('notes_pdf_index'), isFalse);
    expect(await Hive.boxExists('notes_pdf_v2'), isTrue);
    expect(reporter.hints, isEmpty);
  });

  test('SEC-12: nothing is deleted when the old boxes do not exist', () async {
    final deleted = <String>[];
    await deleteLegacyNotesBoxes(
      reporter,
      boxExists: (_) async => false,
      deleteBox: (name) async => deleted.add(name),
    );
    expect(deleted, isEmpty);
    expect(reporter.hints, isEmpty);
  });

  test(
    'SEC-12: a failed delete is reported with a fixed hint and does not throw',
    () async {
      final attempted = <String>[];
      await deleteLegacyNotesBoxes(
        reporter,
        boxExists: (_) async => true,
        deleteBox: (name) async {
          attempted.add(name);
          throw const FileSystemLikeError();
        },
      );
      // The second box is still tried after the first fails.
      expect(attempted, ['notes_pdf', 'notes_pdf_index']);
      expect(reporter.hints, [
        'Delete old notes cache',
        'Delete old notes cache',
      ]);
    },
  );

  test('SEC-12: a failing existence check is reported, not thrown', () async {
    await deleteLegacyNotesBoxes(
      reporter,
      boxExists: (_) async => throw const FileSystemLikeError(),
      deleteBox: (_) async {},
    );
    expect(reporter.hints, [
      'Delete old notes cache',
      'Delete old notes cache',
    ]);
  });
}
