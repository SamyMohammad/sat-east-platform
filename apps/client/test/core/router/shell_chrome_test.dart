import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/shell_chrome.dart';

void main() {
  const topicId = 't%2F1';
  final topic = AppRoutes.topic(topicId);
  const coursesBack = (location: AppRoutes.courses, label: 'Back to Courses');
  final topicBack = (location: topic, label: 'Back to topic');
  const mockBack = (location: AppRoutes.mockExams, label: 'Back to Mock Exams');
  const profileBack = (location: AppRoutes.profile, label: 'Back to Profile');

  for (final (path, header, navigation, back)
      in <(String, bool, bool, BackTarget?)>[
        for (final root in [
          AppRoutes.home,
          AppRoutes.courses,
          AppRoutes.skills,
          AppRoutes.mockExams,
          AppRoutes.profile,
          AppRoutes.activate,
          AppRoutes.catalogue,
          AppRoutes.coursePage('sat'),
          AppRoutes.coursePurchase('sat'),
          AppRoutes.orders,
          AppRoutes.signIn,
          AppRoutes.signUp,
          AppRoutes.checkInbox,
          AppRoutes.devices,
          AppRoutes.forgotPassword,
          AppRoutes.resetPassword,
          AppRoutes.webOnly,
          AppRoutes.gallery,
        ])
          (root, true, true, null),
        (topic, true, true, coursesBack),
        (AppRoutes.mockStart, true, true, mockBack),
        (AppRoutes.mockRun('g'), true, false, mockBack),
        (AppRoutes.licenses, false, true, profileBack),
        (AppRoutes.practice(topicId), false, true, topicBack),
        (AppRoutes.homework(topicId), false, true, topicBack),
        (AppRoutes.review(topicId), false, true, topicBack),
        (
          AppRoutes.attemptReview('a1'),
          false,
          true,
          (
            location: AppRoutes.courses,
            label: 'Back',
          ),
        ),
        (AppRoutes.video(topicId, 'v1'), false, true, topicBack),
        (AppRoutes.notes(topicId, 'n1'), false, true, topicBack),
        (AppRoutes.quiz(topicId), false, false, topicBack),
        (AppRoutes.quizResult(topicId), false, true, topicBack),
      ]) {
    test('F-4: chrome and back destination for $path', () {
      final chrome = shellChromeFor(path);
      expect(
        (
          chrome.showHeader,
          chrome.showNavigation,
          chrome.back,
          backTarget(path),
        ),
        (header, navigation, back, back),
      );
    });
  }
}
