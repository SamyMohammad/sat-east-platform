import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/links/support_contact.dart';

void main() {
  for (final raw in [
    'mailto:teacher@example.com',
    'https://example.com/help',
    'tel:+200000000000',
  ]) {
    test('ACC-02: $raw is a contact link', () {
      expect(supportContactUri(raw), Uri.parse(raw));
    });
  }

  for (final raw in [
    '',
    '  ',
    'teacher@example.com',
    'http://example.com',
    'javascript:alert(1)',
    'mailto:',
    'https://',
  ]) {
    test('ACC-02: "$raw" shows no contact', () {
      expect(supportContactUri(raw), isNull);
    });
  }
}
