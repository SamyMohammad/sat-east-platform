import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/sales_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/transfer_details_model.dart';
import 'package:sat_east_client/features/teacher/sales/data/repositories/sales_repository_impl.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/course_price.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/fakes/fake_rpc.dart';
import '../sales_fixtures.dart';

T _ok<T>(Result<T> result) => (result as Success<T>).value;
AppError _fail<T>(Result<T> result) => (result as Failure<T>).error;

Map<String, Object?> _methodsJson() => {
  'methods': {
    'instapay': {'ipa': 'sara@instapay', 'receiver_name': 'Sara Ali'},
    'wallet': {
      'number': '01012345678',
      'provider': 'Vodafone Cash',
      'receiver_name': 'Sara Ali',
    },
  },
};

void main() {
  late FakeRpc rpc;
  late SalesRepositoryImpl repo;
  setUp(() {
    rpc = FakeRpc();
    repo = SalesRepositoryImpl(
      SalesRemoteDataSource(rpc.call, (_) async => Uint8List(0)),
      PaymentNotifyRemoteDataSource((_, _) async => null),
    );
  });

  group('listPrices', () {
    test('ADM-05: maps priced, unpriced and draft courses', () async {
      rpc.response = [
        coursePriceJson(),
        coursePriceJson(id: 'c2', title: 'EST', published: false, amount: null),
      ];
      final prices = _ok(await repo.listPrices());
      expect(rpc.calls.single.$1, 'teacher_list_prices');
      expect(rpc.calls.single.$2, isEmpty);
      expect(prices, hasLength(2));
      expect(prices[0].amountMinor, 120000);
      expect(prices[0].currency, 'EGP');
      expect(prices[0].hasPrice, isTrue);
      expect(prices[1].isPublished, isFalse);
      expect(prices[1].amountMinor, isNull);
      expect(prices[1].hasPrice, isFalse);
    });

    test('ADM-05: an empty list is a success', () async {
      rpc.response = <Object>[];
      expect(_ok(await repo.listPrices()), isEmpty);
    });

    for (final bad in <Object?>[
      null,
      {'rows': 1},
      ['x'],
      [coursePriceJson(amount: '12')],
      [coursePriceJson(currency: 5)],
      [
        {...coursePriceJson(), 'is_published': 'yes'},
      ],
      [
        {...coursePriceJson(), 'title': ''},
      ],
    ]) {
      test('ADM-05: listPrices rejects payload $bad', () async {
        rpc.response = bad;
        expect(_fail(await repo.listPrices()).code, ErrorCodes.internal);
      });
    }

    test('ADM-05: listPrices maps forbidden', () async {
      rpc.error = const PostgrestException(message: ErrorCodes.forbidden);
      expect(_fail(await repo.listPrices()).code, ErrorCodes.forbidden);
    });

    test('ADM-05: listPrices maps network errors', () async {
      rpc.error = const SocketException('offline');
      expect(_fail(await repo.listPrices()).code, ErrorCodes.network);
    });
  });

  group('setPrice', () {
    test('ADM-05: sends the course id and minor units', () async {
      rpc.response = {'ok': true, 'price_id': 'p1', 'amount_minor': 150000};
      expect(await repo.setPrice('c1', 150000), isA<Success<void>>());
      expect(rpc.calls.single.$1, 'teacher_set_price');
      expect(
        rpc.calls.single.$2,
        equals({'p_course_id': 'c1', 'p_amount_minor': 150000}),
      );
    });

    test('ADM-05: maps invalid_input', () async {
      rpc.error = const PostgrestException(message: ErrorCodes.invalidInput);
      expect(_fail(await repo.setPrice('c1', 0)).code, ErrorCodes.invalidInput);
    });

    test('ADM-05: a payload without ok is an internal error', () async {
      rpc.response = {'ok': false};
      expect(_fail(await repo.setPrice('c1', 100)).code, ErrorCodes.internal);
    });

    test('ADM-05: an unknown server message maps to internal', () async {
      rpc.error = const PostgrestException(message: 'boom');
      expect(_fail(await repo.setPrice('c1', 100)).code, ErrorCodes.internal);
    });
  });

  group('payment settings', () {
    test('ADM-05: get maps both methods', () async {
      rpc.response = _methodsJson();
      final details = _ok(await repo.getPaymentSettings());
      expect(rpc.calls.single.$1, 'teacher_get_payment_settings');
      expect(details, sampleTransfer);
    });

    test('ADM-05: get reads missing methods and keys as empty', () async {
      rpc.response = {
        'methods': {
          'instapay': {'ipa': 'a@b'},
        },
      };
      final details = _ok(await repo.getPaymentSettings());
      expect(details.instapay.ipa, 'a@b');
      expect(details.instapay.receiverName, '');
      expect(details.wallet.number, '');
    });

    test('ADM-05: get reads a null setting as empty details', () async {
      rpc.response = {'methods': null};
      expect(_ok(await repo.getPaymentSettings()), TransferDetails.empty);
    });

    for (final bad in <Object?>[
      null,
      <Object?>[],
      {'methods': 'x'},
      {
        'methods': {'instapay': 'x'},
      },
      {
        'methods': {
          'wallet': {'number': 5},
        },
      },
    ]) {
      test('ADM-05: get rejects payload $bad', () async {
        rpc.response = bad;
        expect(
          _fail(await repo.getPaymentSettings()).code,
          ErrorCodes.internal,
        );
      });
    }

    test('ADM-05: get maps forbidden', () async {
      rpc.error = const PostgrestException(message: ErrorCodes.forbidden);
      expect(_fail(await repo.getPaymentSettings()).code, ErrorCodes.forbidden);
    });

    test('ADM-05: save sends exactly the keys the server accepts', () async {
      rpc.response = {'ok': true, ..._methodsJson()};
      final saved = _ok(await repo.savePaymentSettings(sampleTransfer));
      expect(saved, sampleTransfer);
      expect(rpc.calls.single.$1, 'teacher_save_payment_settings');
      expect(
        rpc.calls.single.$2,
        equals({
          'p_methods': {
            'instapay': {'ipa': 'sara@instapay', 'receiver_name': 'Sara Ali'},
            'wallet': {
              'number': '01012345678',
              'provider': 'Vodafone Cash',
              'receiver_name': 'Sara Ali',
            },
          },
        }),
      );
    });

    test('ADM-05: transferDetailsToJson round-trips', () {
      expect(
        transferDetailsFromJson({
          'methods': transferDetailsToJson(sampleTransfer),
        }),
        sampleTransfer,
      );
    });

    test('ADM-05: save maps invalid_input', () async {
      rpc.error = const PostgrestException(message: ErrorCodes.invalidInput);
      expect(
        _fail(await repo.savePaymentSettings(sampleTransfer)).code,
        ErrorCodes.invalidInput,
      );
    });

    test('ADM-05: save maps network errors', () async {
      rpc.error = const SocketException('offline');
      expect(
        _fail(await repo.savePaymentSettings(sampleTransfer)).code,
        ErrorCodes.network,
      );
    });
  });

  group('assistants', () {
    test('ADM-08: list maps rows, a missing name and a missing date', () async {
      rpc.response = [
        assistantJson(),
        assistantJson(id: 'u2', name: null, email: 'x@y.co', since: null),
      ];
      final list = _ok(await repo.listAssistants());
      expect(rpc.calls.single.$1, 'teacher_list_assistants');
      expect(list[0].name, 'Omar Hassan');
      expect(list[0].since, DateTime.utc(2026, 12, 1, 9));
      expect(list[0].label, 'Omar Hassan');
      expect(list[1].name, '');
      expect(list[1].label, 'x@y.co');
      expect(list[1].since, isNull);
    });

    test('ADM-08: an empty list is a success', () async {
      rpc.response = <Object>[];
      expect(_ok(await repo.listAssistants()), isEmpty);
    });

    for (final bad in <Object?>[
      null,
      {'x': 1},
      [1],
      [assistantJson(email: '')],
      [
        {...assistantJson(), 'user_id': null},
      ],
      [
        {...assistantJson(), 'name': 4},
      ],
      [assistantJson(since: 'not a date')],
    ]) {
      test('ADM-08: list rejects payload $bad', () async {
        rpc.response = bad;
        expect(_fail(await repo.listAssistants()).code, ErrorCodes.internal);
      });
    }

    test('ADM-08: list maps forbidden', () async {
      rpc.error = const PostgrestException(message: ErrorCodes.forbidden);
      expect(_fail(await repo.listAssistants()).code, ErrorCodes.forbidden);
    });

    test('ADM-08: add sends the email and enabled true', () async {
      rpc.response = {'ok': true, 'user_id': 'u1', 'role': 'assistant'};
      await repo.setAssistant('omar@example.com', enabled: true);
      expect(rpc.calls.single.$1, 'teacher_set_assistant');
      expect(
        rpc.calls.single.$2,
        equals({'p_email': 'omar@example.com', 'p_enabled': true}),
      );
    });

    test('ADM-08: remove sends enabled false', () async {
      rpc.response = {'ok': true, 'user_id': 'u1', 'role': 'student'};
      await repo.setAssistant('omar@example.com', enabled: false);
      expect(rpc.calls.single.$2['p_enabled'], false);
    });

    for (final code in [
      ErrorCodes.studentNotFound,
      ErrorCodes.forbidden,
      ErrorCodes.invalidInput,
    ]) {
      test('ADM-08: setAssistant maps $code', () async {
        rpc.error = PostgrestException(message: code);
        expect(
          _fail(await repo.setAssistant('a@b.co', enabled: true)).code,
          code,
        );
      });
    }

    test('ADM-08: a payload without ok is an internal error', () async {
      rpc.response = {'role': 'assistant'};
      expect(
        _fail(await repo.setAssistant('a@b.co', enabled: true)).code,
        ErrorCodes.internal,
      );
    });
  });

  test('ADM-05: CoursePrice.withAmount defaults the currency to EGP', () {
    final updated = coursePrice(amount: null).withAmount(50000);
    expect(updated.amountMinor, 50000);
    expect(updated.currency, 'EGP');
    expect(updated, isA<CoursePrice>());
    expect(
      const Assistant(userId: 'a', name: '', email: 'e@x.co').label,
      'e@x.co',
    );
  });
}
