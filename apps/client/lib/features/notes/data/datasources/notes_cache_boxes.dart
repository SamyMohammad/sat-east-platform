import 'package:hive_ce/hive.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';

/// Current notes cache boxes (SEC-12). The first version was renamed because it
/// holds clean copies of the PDFs; the stamped copies go into new boxes.
const notesPdfBoxName = 'notes_pdf_v2';
const notesPdfIndexBoxName = 'notes_pdf_index_v2';

/// The first version's boxes, to be deleted from disk at startup.
const legacyNotesBoxNames = ['notes_pdf', 'notes_pdf_index'];

/// Deletes the legacy boxes. Never throws: a failure is reported with a fixed
/// hint (no box content, no user data) and startup goes on; each box is tried
/// on its own. Nothing is deleted when the box does not exist, so it costs one
/// existence check per box after the first run.
Future<void> deleteLegacyNotesBoxes(
  ErrorReporter reporter, {
  Future<bool> Function(String name)? boxExists,
  Future<void> Function(String name)? deleteBox,
}) async {
  final exists = boxExists ?? Hive.boxExists;
  final delete = deleteBox ?? Hive.deleteBoxFromDisk;
  for (final name in legacyNotesBoxNames) {
    try {
      if (await exists(name)) await delete(name);
    } on Object catch (error, stack) {
      await reporter.captureError(
        error,
        stack,
        hint: 'Delete old notes cache',
      );
    }
  }
}
