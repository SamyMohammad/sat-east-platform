import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/router/return_path.dart';

void main() {
  group('PAY-02 safeReturnPath', () {
    test('accepts a checkout path', () {
      expect(
        safeReturnPath('/catalogue/sat-math-2/buy'),
        '/catalogue/sat-math-2/buy',
      );
    });

    for (final raw in <String?>[
      null,
      '',
      '//evil.com',
      '//evil.com/catalogue/x/buy',
      'https://evil.com/catalogue/x/buy',
      'javascript:alert(1)',
      '/catalogue/x/buy/extra',
      '/catalogue/x/buy?x=1',
      '/catalogue/x/buy#frag',
      '/catalogue/../buy',
      '/catalogue/../x/buy',
      '/catalogue/X/buy',
      '/catalogue//buy',
      '/catalogue/x',
      '/home',
      '/catalogue/x/buy\n',
    ]) {
      test('rejects ${raw == null ? 'null' : "'$raw'"}', () {
        expect(safeReturnPath(raw), isNull);
      });
    }
  });

  group('PAY-02 initialLocationFor', () {
    test('sends a valid next to sign-in with from', () {
      final base = Uri.parse(
        'https://app.example.com/?next=%2Fcatalogue%2Fsat-math%2Fbuy',
      );
      expect(
        initialLocationFor(base),
        '/sign-in?from=%2Fcatalogue%2Fsat-math%2Fbuy',
      );
    });

    test('returns null when next is absent', () {
      expect(initialLocationFor(Uri.parse('https://app.example.com/')), isNull);
    });

    test('returns null when next is invalid', () {
      expect(
        initialLocationFor(
          Uri.parse('https://app.example.com/?next=%2F%2Fevil.com'),
        ),
        isNull,
      );
    });
  });

  group('PAY-02 withReturnTo', () {
    test('appends a valid from', () {
      expect(
        withReturnTo('/sign-up', '/catalogue/x/buy'),
        '/sign-up?from=%2Fcatalogue%2Fx%2Fbuy',
      );
    });

    test('keeps the path when from is missing or invalid', () {
      expect(withReturnTo('/sign-up', null), '/sign-up');
      expect(withReturnTo('/sign-up', '//evil.com'), '/sign-up');
    });
  });
}
