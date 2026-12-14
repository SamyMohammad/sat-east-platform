import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';

import '../codes_fixtures.dart';

void main() {
  group('ActivationCode', () {
    test('PAY-06: display groups the code in fours with dashes', () {
      final code = detail().codes.firstWhere((c) => c.code == 'ABCDEFGH2345');
      expect(code.display, 'ABCD-EFGH-2345');
    });

    test('PAY-06: display of a short code keeps every character', () {
      const code = ActivationCode(id: 'k', code: 'ABCDEF');
      expect(code.display, 'ABCD-EF');
    });

    test('PAY-06: redeemed means redeemedAt is set', () {
      final codes = detail().codes;
      expect(codes.first.isRedeemed, isTrue);
      expect(codes.last.isRedeemed, isFalse);
    });

    test('PAY-06: a deleted student is still redeemed', () {
      final code = detail(
        codes: [redeemedCodeJson(name: null, email: null)],
      ).codes.single;
      expect(code.isRedeemed, isTrue);
      expect(code.studentName, isNull);
      expect(code.studentEmail, isNull);
    });

    test('PAY-06: toString never shows the code', () {
      final code = detail().codes.first;
      expect(code.toString(), isNot(contains(code.code)));
    });
  });

  group('CodeBatchDetail', () {
    test('PAY-06: unusedCodes are the codes nobody redeemed', () {
      final unused = detail().unusedCodes;
      expect(unused.map((c) => c.code), ['ABCDEFGH2345', 'TUVWXYZ23456']);
    });

    test('PAY-06: unusedCodes is empty when all are redeemed', () {
      expect(detail(codes: [redeemedCodeJson()]).unusedCodes, isEmpty);
    });

    test('PAY-06: toString never shows a code', () {
      final text = detail().toString();
      expect(text, isNot(contains('ABCDEFGH2345')));
      expect(text, isNot(contains('JKMNPQRS6789')));
    });
  });

  group('CodeBatchesPage', () {
    test('PAY-06: range and paging of the first page', () {
      final page = pageOf(
        rows: [
          batchJson(),
          batchJson(id: 'b2'),
        ],
        total: 45,
      );
      expect(page.start, 1);
      expect(page.end, 2);
      expect(page.hasPrevious, isFalse);
      expect(page.hasNext, isTrue);
    });

    test('PAY-06: range and paging of the last page', () {
      final page = pageOf(total: 21, page: 2);
      expect(page.start, 21);
      expect(page.end, 21);
      expect(page.hasPrevious, isTrue);
      expect(page.hasNext, isFalse);
    });

    test('PAY-06: an empty page has no range', () {
      final page = pageOf(rows: [], total: 0);
      expect(page.start, 0);
      expect(page.end, 0);
      expect(page.hasNext, isFalse);
    });
  });
}
