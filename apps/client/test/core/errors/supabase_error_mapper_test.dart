import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_copy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('SEC-01: revoked device reaches video error copy', () {
    expect(
      mapFunctionException(
        const FunctionException(
          status: 400,
          details: {
            'error': {'code': 'device_revoked'},
          },
        ),
      ).code,
      'device_revoked',
    );
  });

  group('LRN-02: mapFunctionException', () {
    for (final (details, status, expected) in <(Object?, int, String)>[
      (
        {
          'error': {'code': 'video_needed'},
        },
        400,
        'video_needed',
      ),
      (
        {
          'error': {'code': 'topic_locked'},
        },
        400,
        'topic_locked',
      ),
      (
        {
          'error': {'code': 'boom'},
        },
        400,
        'internal',
      ),
      (null, 401, 'not_authenticated'),
      ('plain text', 500, 'internal'),
    ]) {
      test('maps $details with status $status to $expected', () {
        expect(
          mapFunctionException(
            FunctionException(status: status, details: details),
          ).code,
          expected,
        );
      });
    }
    test('LRN-04: review_needed is a server code with quiz copy', () {
      expect(ErrorCodes.isServerCode(ErrorCodes.reviewNeeded), isTrue);
      expect(
        QuizCopy.errorBody(ErrorCodes.reviewNeeded),
        isNot(LearningCopy.genericBody),
      );
    });
    test('recognizes video server codes', () {
      expect(ErrorCodes.isServerCode('video_needed'), isTrue);
      expect(ErrorCodes.isServerCode('playback_superseded'), isTrue);
      expect(ErrorCodes.isServerCode('quota_exceeded'), isTrue);
      expect(ErrorCodes.isServerCode(ErrorCodes.unsupported), isFalse);
    });
  });
  for (final code in [
    'practice_needed',
    'cooldown_active',
    'deadline_passed',
  ]) {
    test('PRC-03: preserves quiz server error $code', () {
      expect(
        mapPostgrestException(PostgrestException(message: code)).code,
        code,
      );
    });
  }

  group('P1-2: mapAuthException', () {
    const cases = <String, String>{
      'invalid_credentials': ErrorCodes.invalidCredentials,
      'email_not_confirmed': ErrorCodes.emailNotConfirmed,
      'user_already_exists': ErrorCodes.emailTaken,
      'email_exists': ErrorCodes.emailTaken,
      'weak_password': ErrorCodes.weakPassword,
      'over_request_rate_limit': ErrorCodes.rateLimited,
      'over_email_send_rate_limit': ErrorCodes.rateLimited,
    };
    for (final entry in cases.entries) {
      test('P1-2: maps ${entry.key} to ${entry.value}', () {
        final error = mapAuthException(
          AuthApiException('boom', statusCode: '400', code: entry.key),
        );
        expect(error.code, entry.value);
      });
    }

    test('P1-2: maps unknown code to internal', () {
      final error = mapAuthException(
        const AuthApiException(
          'boom',
          statusCode: '500',
          code: 'something_new',
        ),
      );
      expect(error.code, ErrorCodes.internal);
    });

    test('P1-2: maps null code on AuthException to internal', () {
      expect(
        mapAuthException(const AuthException('boom')).code,
        ErrorCodes.internal,
      );
    });

    test('P1-2: maps retryable fetch exception with null code to network', () {
      expect(
        mapAuthException(AuthRetryableFetchException()).code,
        ErrorCodes.network,
      );
    });

    test('P1-2: keeps original message for logs', () {
      final error = mapAuthException(
        const AuthApiException('raw text', code: 'invalid_credentials'),
      );
      expect(error.message, 'raw text');
    });
  });

  group('P1-2: mapPostgrestException', () {
    const known = [
      ErrorCodes.notAuthenticated,
      ErrorCodes.forbidden,
      ErrorCodes.invalidInput,
      ErrorCodes.deviceLimit,
      ErrorCodes.rateLimited,
      ErrorCodes.internal,
    ];
    for (final code in known) {
      test('P1-2: maps message $code to the same code', () {
        expect(
          mapPostgrestException(PostgrestException(message: code)).code,
          code,
        );
      });
    }

    test('MCK-03: mapPostgrestException keeps mock_form_published', () {
      final error = mapPostgrestException(
        const PostgrestException(message: 'mock_form_published'),
      );
      expect(error.code, ErrorCodes.mockFormPublished);
      expect(ErrorCodes.mockFormPublished, 'mock_form_published');
    });

    for (final (code, constant) in [
      ('mock_locked', ErrorCodes.mockLocked),
      ('mock_none_available', ErrorCodes.mockNoneAvailable),
      ('mock_settings_invalid', ErrorCodes.mockSettingsInvalid),
    ]) {
      test('MCK-01: mapPostgrestException keeps $code', () {
        final error = mapPostgrestException(PostgrestException(message: code));
        expect(error.code, constant);
        expect(constant, code);
        expect(ErrorCodes.isServerCode(code), isTrue);
      });
    }

    for (final (code, constant) in [
      ('coupon_not_found', ErrorCodes.couponNotFound),
      ('coupon_code_taken', ErrorCodes.couponCodeTaken),
      ('coupon_covers_price', ErrorCodes.couponCoversPrice),
    ]) {
      test('PAY-05: mapPostgrestException keeps $code', () {
        final error = mapPostgrestException(PostgrestException(message: code));
        expect(error.code, constant);
        expect(constant, code);
        expect(ErrorCodes.isServerCode(code), isTrue);
      });
    }

    test('SEC-12: mapFunctionException keeps notes_invalid_pdf', () {
      final error = mapFunctionException(
        const FunctionException(
          status: 400,
          details: {
            'error': {'code': 'notes_invalid_pdf', 'message': 'x'},
          },
        ),
      );
      expect(error.code, ErrorCodes.notesInvalidPdf);
      expect(ErrorCodes.isServerCode('notes_invalid_pdf'), isTrue);
    });

    for (final code in ['not_enrolled', 'access_expired', 'topic_locked']) {
      test('L-1: mapPostgrestException keeps $code', () {
        expect(
          mapPostgrestException(PostgrestException(message: code)).code,
          code,
        );
      });
    }

    test('P1-2: maps unknown message to internal', () {
      final error = mapPostgrestException(
        const PostgrestException(message: 'relation x does not exist'),
      );
      expect(error.code, ErrorCodes.internal);
    });

    test('P1-2: keeps original message for logs', () {
      final error = mapPostgrestException(
        const PostgrestException(message: 'weird failure'),
      );
      expect(error.message, 'weird failure');
    });
  });

  group('P1-2: mapUnknownError', () {
    test('P1-2: maps SocketException to network', () {
      expect(
        mapUnknownError(const SocketException('offline')).code,
        ErrorCodes.network,
      );
    });

    test('P1-2: maps TimeoutException to network', () {
      expect(
        mapUnknownError(TimeoutException('slow')).code,
        ErrorCodes.network,
      );
    });

    test('P1-2: maps http ClientException to network', () {
      expect(mapUnknownError(ClientException('x')).code, ErrorCodes.network);
    });

    test('P1-2: maps any other error to internal', () {
      expect(mapUnknownError(StateError('bug')).code, ErrorCodes.internal);
    });
  });
}
