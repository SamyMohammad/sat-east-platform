import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';

AuthState _signedIn(UserRole role) =>
    AuthSignedIn(AppUser(id: 'u1', email: 'e', role: role));

String? _redirect(UserRole role, String path, {required bool purchase}) =>
    authRedirect(
      _signedIn(role),
      path,
      galleryEnabled: false,
      purchaseEnabled: purchase,
    );

const _requests = '/teacher/sales/requests';

void main() {
  group('ADM-08 assistant, purchase on', () {
    for (final entry in <String, String?>{
      AppRoutes.home: _requests,
      '/courses': _requests,
      '/catalogue': _requests,
      '/profile': _requests,
      '/teacher': _requests,
      '/teacher/settings': _requests,
      '/teacher/sales': _requests,
      _requests: null,
      '$_requests/abc': null,
      '/teacher/sales/requestsx': _requests,
      '/teacher/sales/coupons': _requests,
      '/teacher/sales/codes': _requests,
      '/teacher/sales/codes/b1': _requests,
      '/teacher/sales/prices': _requests,
      '/teacher/sales/assistants': _requests,
      // Signed-in on an auth route is the post-sign-in landing.
      '/sign-in': _requests,
      '/sign-up': _requests,
      '/reset-password': _requests,
      '/check-inbox': _requests,
      '/devices': _requests,
    }.entries) {
      test('${entry.key} -> ${entry.value}', () {
        expect(
          _redirect(UserRole.assistant, entry.key, purchase: true),
          entry.value,
        );
      });
    }

    test('signed-out assistant-less state keeps auth routes reachable', () {
      for (final path in ['/sign-in', '/sign-up', '/forgot-password']) {
        expect(
          authRedirect(
            const AuthSignedOut(),
            path,
            galleryEnabled: false,
            purchaseEnabled: true,
          ),
          isNull,
          reason: path,
        );
      }
    });

    test('redirect output is a fixed point', () {
      for (final path in [AppRoutes.home, '/teacher', '/sign-in', '/devices']) {
        final target = _redirect(UserRole.assistant, path, purchase: true)!;
        expect(_redirect(UserRole.assistant, target, purchase: true), isNull);
      }
    });
  });

  group('ADM-08 assistant, purchase off behaves like a student', () {
    for (final entry in <String, String?>{
      AppRoutes.home: null,
      '/teacher': AppRoutes.home,
      '/teacher/settings': AppRoutes.home,
      _requests: AppRoutes.home,
      '$_requests/abc': AppRoutes.home,
      '/teacher/sales/coupons': AppRoutes.home,
      '/teacher/sales/codes': AppRoutes.home,
      '/teacher/sales/codes/b1': AppRoutes.home,
      '/sign-in': AppRoutes.home,
    }.entries) {
      test('${entry.key} -> ${entry.value}', () {
        expect(
          _redirect(UserRole.assistant, entry.key, purchase: false),
          entry.value,
        );
        expect(
          _redirect(UserRole.assistant, entry.key, purchase: false),
          _redirect(UserRole.student, entry.key, purchase: false),
        );
      });
    }
  });

  group('ADM-08 teacher', () {
    test('keeps current behaviour with the flag on', () {
      expect(_redirect(UserRole.teacher, '/teacher', purchase: true), isNull);
      expect(
        _redirect(UserRole.teacher, AppRoutes.home, purchase: true),
        isNull,
      );
      expect(
        _redirect(UserRole.teacher, '/teacher/settings', purchase: true),
        isNull,
      );
      expect(
        _redirect(UserRole.teacher, '/sign-in', purchase: true),
        '/teacher',
      );
      expect(_redirect(UserRole.teacher, _requests, purchase: true), isNull);
      for (final path in [
        '/teacher/sales/coupons',
        '/teacher/sales/codes',
        '/teacher/sales/codes/b1',
      ]) {
        expect(_redirect(UserRole.teacher, path, purchase: true), isNull);
      }
    });

    test('flag off sends every /teacher/sales path to /teacher', () {
      for (final path in [
        '/teacher/sales',
        _requests,
        '$_requests/abc',
        '/teacher/sales/coupons',
        '/teacher/sales/codes',
        '/teacher/sales/codes/b1',
      ]) {
        expect(
          _redirect(UserRole.teacher, path, purchase: false),
          '/teacher',
          reason: path,
        );
      }
      expect(
        _redirect(UserRole.teacher, '/teacher/salesx', purchase: false),
        isNull,
      );
      expect(
        _redirect(UserRole.teacher, '/teacher/settings', purchase: false),
        isNull,
      );
    });
  });

  group('ADM-08 student and parent', () {
    for (final role in [UserRole.student, UserRole.parent]) {
      for (final purchase in [true, false]) {
        test('$role purchase=$purchase unchanged', () {
          expect(_redirect(role, AppRoutes.home, purchase: purchase), isNull);
          expect(
            _redirect(role, '/teacher/sales/requests', purchase: purchase),
            AppRoutes.home,
          );
          expect(
            _redirect(role, '/teacher', purchase: purchase),
            AppRoutes.home,
          );
          expect(
            _redirect(role, '/sign-in', purchase: purchase),
            AppRoutes.home,
          );
        });
      }
    }
  });
}
