import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/teacher/notes/presentation/teacher_notes_copy.dart';

void main() {
  test('SEC-12: an unprotectable or unreadable PDF has one clear message', () {
    expect(
      teacherNotesError('notes_invalid_pdf'),
      "This PDF can't be protected. Export it again and re-upload.",
    );
  });
  test('SEC-12: device_revoked and rate_limited have their own message', () {
    expect(
      teacherNotesError('device_revoked'),
      'This device was signed out. Sign in again.',
    );
    expect(
      teacherNotesError('rate_limited'),
      'Too many tries. Wait a minute and retry.',
    );
  });
  test('C-3: an unknown failure asks to check the connection', () {
    expect(
      teacherNotesError('internal'),
      "Couldn't save. Check your connection and try again.",
    );
  });
}
