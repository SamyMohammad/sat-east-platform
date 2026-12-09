import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/payments/data/models/order_model.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';

import '../payments_fixtures.dart';

void main() {
  for (final status in OrderStatus.values) {
    test('PAY-02: parses status ${status.wireName}', () {
      final order = orderFromJson(orderJson(status: status.wireName));

      expect(order.status, status);
    });
  }

  test('PAY-02: parses an instapay order exactly as received', () {
    final order = orderFromJson(orderJson());

    expect(order.id, 'order-1');
    expect(order.courseId, 'course-1');
    expect(order.courseTitle, 'SAT Math');
    expect(order.courseSlug, 'sat-math');
    expect(order.amountMinor, 150000);
    expect(order.currency, 'EGP');
    expect(order.method, PaymentMethod.instapay);
    expect(order.targetTestDate, DateTime(2027, 3, 15));
    expect(order.expiresAt, DateTime.utc(2026, 12, 12, 10));
    expect(order.createdAt, DateTime.utc(2026, 12, 9, 10));
    expect(order.decidedAt, isNull);
    expect(
      order.receiver,
      const InstapayReceiver(ipa: 'amr@instapay', receiverName: 'Amr'),
    );
    expect(order.receiver!.isConfigured, isTrue);
  });

  test('PAY-02: parses a wallet receiver', () {
    final order = orderFromJson(
      orderJson(
        method: 'wallet',
        receiver: {
          'number': '0100',
          'provider': 'Vodafone',
          'receiver_name': 'Amr',
        },
      ),
    );

    expect(
      order.receiver,
      const WalletReceiver(
        number: '0100',
        provider: 'Vodafone',
        receiverName: 'Amr',
      ),
    );
  });

  test('PAY-02: an empty receiver parses but is not configured', () {
    final instapay = orderFromJson(
      orderJson(receiver: {'ipa': '', 'receiver_name': ''}),
    );
    final wallet = orderFromJson(orderJson(method: 'wallet', receiver: {}));

    expect(instapay.receiver!.isConfigured, isFalse);
    expect(wallet.receiver!.isConfigured, isFalse);
  });

  test('PAY-02: a missing receiver and course fields are null', () {
    final json = orderJson(receiver: null)
      ..remove('course_title')
      ..remove('course_slug')
      ..remove('created_at');

    final order = orderFromJson(json);

    expect(order.receiver, isNull);
    expect(order.courseTitle, isNull);
    expect(order.createdAt, isNull);
  });

  test('PAY-02: keeps the reject reason', () {
    final json = orderJson(status: 'rejected')..['reject_reason'] = 'Blurry';

    expect(orderFromJson(json).rejectReason, 'Blurry');
  });

  group('malformed', () {
    final cases = <String, Map<String, Object?> Function()>{
      'unknown status': () => orderJson(status: 'paid'),
      'missing id': () => orderJson()..remove('id'),
      'empty course id': () => orderJson(courseId: ''),
      'string amount': () => orderJson()..['amount_minor'] = '150000',
      'negative amount': () => orderJson()..['amount_minor'] = -1,
      'missing currency': () => orderJson()..remove('currency'),
      'bad date': () => orderJson()..['expires_at'] = 'not-a-date',
      'non-map receiver': () => orderJson(receiver: 'x'),
      'non-string receiver field': () =>
          orderJson(receiver: {'ipa': 5, 'receiver_name': 'A'}),
    };
    for (final entry in cases.entries) {
      test('PAY-02: ${entry.key} throws FormatException', () {
        expect(() => orderFromJson(entry.value()), throwsFormatException);
      });
    }
  });

  test('PAY-02: legacy order without a method parses with null method', () {
    final json = orderJson()..['payment_method'] = null;

    final order = orderFromJson(json);

    expect(order.method, isNull);
    expect(order.receiver, isNull);
  });
}
