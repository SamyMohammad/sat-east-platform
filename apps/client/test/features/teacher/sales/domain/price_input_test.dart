import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/price_input.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';

void main() {
  group('poundsToMinor', () {
    for (final (text, minor) in [
      ('1', 100),
      ('1200', 120000),
      ('  350  ', 35000),
      ('0012', 1200),
      ('9999999', 999999900),
    ]) {
      test('ADM-05: "$text" is $minor minor units', () {
        expect(poundsToMinor(text), minor);
      });
    }

    for (final text in [
      '',
      '   ',
      '0',
      '000',
      '-5',
      '12.5',
      '12,5',
      '1e3',
      'abc',
      '12 3',
      '+5',
      '\u0661\u0662',
      '10000000',
    ]) {
      test('ADM-05: "$text" is rejected', () {
        expect(poundsToMinor(text), isNull);
      });
    }

    test('ADM-05: the largest accepted price fits the int column', () {
      expect(poundsToMinor('9999999'), lessThan(2147483647));
    });
  });

  group('looksLikeEmail', () {
    test('ADM-08: accepts ordinary and padded addresses', () {
      expect(looksLikeEmail('omar@example.com'), isTrue);
      expect(looksLikeEmail('  omar@example.com '), isTrue);
    });

    for (final text in ['', 'omar', 'omar@', '@example.com', 'a b@c.com']) {
      test('ADM-08: rejects "$text"', () {
        expect(looksLikeEmail(text), isFalse);
      });
    }
  });

  group('TransferDetails', () {
    test('ADM-05: withValue changes only the chosen field', () {
      final changed = TransferDetails.empty.withValue(
        TransferField.walletProvider,
        'Vodafone Cash',
      );
      expect(changed.wallet.provider, 'Vodafone Cash');
      expect(changed.valueOf(TransferField.instapayIpa), '');
      expect(changed.valueOf(TransferField.walletNumber), '');
    });

    test('ADM-05: trimmed trims every value', () {
      final padded = TransferDetails.empty
          .withValue(TransferField.instapayIpa, '  a@b ')
          .withValue(TransferField.walletReceiverName, ' Sara ');
      final trimmed = padded.trimmed();
      expect(trimmed.instapay.ipa, 'a@b');
      expect(trimmed.wallet.receiverName, 'Sara');
    });

    test('ADM-05: a value of 100 characters is valid, 101 is not', () {
      final ok = TransferDetails.empty.withValue(
        TransferField.walletNumber,
        'x' * 100,
      );
      final tooLong = TransferDetails.empty.withValue(
        TransferField.walletNumber,
        'x' * 101,
      );
      expect(ok.isValid, isTrue);
      expect(tooLong.isValid, isFalse);
    });

    test('ADM-05: empty details are valid (not configured yet)', () {
      expect(TransferDetails.empty.isValid, isTrue);
    });
  });
}
