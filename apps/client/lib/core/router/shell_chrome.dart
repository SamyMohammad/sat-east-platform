import 'package:flutter/foundation.dart';

typedef BackTarget = ({String location, String label});

@immutable
class ShellChrome {
  const ShellChrome({
    this.showHeader = true,
    this.showNavigation = true,
    this.back,
  });

  final bool showHeader;
  final bool showNavigation;
  final BackTarget? back;
}

BackTarget? backTarget(String path) => switch (_segments(path)) {
  ['courses', 'topics', _] => (
    location: '/courses',
    label: 'Back to Courses',
  ),
  [
    'courses',
    'attempts',
    _,
    'review',
  ] =>
    (location: '/courses', label: 'Back'),
  [
    'courses',
    'topics',
    final id,
    'practice' || 'homework' || 'review' || 'quiz',
  ] ||
  ['courses', 'topics', final id, 'quiz', 'result'] ||
  [
    'courses',
    'topics',
    final id,
    'video' || 'notes',
    _,
  ] => (location: '/courses/topics/$id', label: 'Back to topic'),
  ['mock-exams', 'start'] || ['mock-exams', 'run', _] => (
    location: '/mock-exams',
    label: 'Back to Mock Exams',
  ),
  ['profile', 'licenses'] => (location: '/profile', label: 'Back to Profile'),
  _ => null,
};

ShellChrome shellChromeFor(String path) {
  final segments = _segments(path);
  return ShellChrome(
    back: backTarget(path),
    showHeader: switch (segments) {
      // The quiz's exam bar has its own leave control.
      [
        'courses',
        'topics',
        _,
        'practice' || 'homework' || 'review' || 'quiz',
      ] ||
      ['courses', 'topics', _, 'quiz', 'result'] ||
      ['courses', 'topics', _, 'video' || 'notes', _] ||
      ['courses', 'attempts', _, 'review'] ||
      ['profile', 'licenses'] => false,
      _ => true,
    },
    showNavigation: switch (segments) {
      ['courses', 'topics', _, 'quiz'] || ['mock-exams', 'run', _] => false,
      _ => true,
    },
  );
}

// Keep path parameters encoded when constructing a parent URL.
List<String> _segments(String path) => path.split('/').skip(1).toList();
