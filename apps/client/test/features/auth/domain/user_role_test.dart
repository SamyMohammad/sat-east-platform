import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';

AppUser _user(UserRole role) => AppUser(id: 'u1', email: 'e', role: role);

void main() {
  group('UserRole.fromWire', () {
    test('ADM-08: maps each wire value', () {
      expect(UserRole.fromWire('student'), UserRole.student);
      expect(UserRole.fromWire('teacher'), UserRole.teacher);
      expect(UserRole.fromWire('assistant'), UserRole.assistant);
      expect(UserRole.fromWire('parent'), UserRole.parent);
    });

    test('ADM-08: unknown value is student', () {
      expect(UserRole.fromWire('admin'), UserRole.student);
      expect(UserRole.fromWire(''), UserRole.student);
      expect(UserRole.fromWire(7), UserRole.student);
    });

    test('ADM-08: null is student', () {
      expect(UserRole.fromWire(null), UserRole.student);
    });
  });

  group('AppUser role getters', () {
    test('ADM-08: defaults to student', () {
      const user = AppUser(id: 'u1', email: 'e');
      expect(user.role, UserRole.student);
      expect(user.isTeacher, isFalse);
      expect(user.isAssistant, isFalse);
      expect(user.canReviewPayments, isFalse);
    });

    test('ADM-08: teacher', () {
      final user = _user(UserRole.teacher);
      expect(user.isTeacher, isTrue);
      expect(user.isAssistant, isFalse);
      expect(user.canReviewPayments, isTrue);
    });

    test('ADM-08: assistant is not a teacher but can review payments', () {
      final user = _user(UserRole.assistant);
      expect(user.isTeacher, isFalse);
      expect(user.isAssistant, isTrue);
      expect(user.canReviewPayments, isTrue);
    });

    test('ADM-08: parent has no staff access', () {
      final user = _user(UserRole.parent);
      expect(user.isTeacher, isFalse);
      expect(user.isAssistant, isFalse);
      expect(user.canReviewPayments, isFalse);
    });

    test('ADM-08: role participates in equality', () {
      expect(_user(UserRole.student), isNot(_user(UserRole.assistant)));
    });
  });
}
