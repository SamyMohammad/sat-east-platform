import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/features/video/data/repositories/hive_player_preferences.dart';

class _Box extends Mock implements Box<String> {}

class _Reporter extends Mock implements ErrorReporter {}

void main() {
  late _Box box;
  late _Reporter reporter;
  late HivePlayerPreferences preferences;
  setUpAll(() => registerFallbackValue(StackTrace.empty));
  setUp(() {
    box = _Box();
    reporter = _Reporter();
    preferences = HivePlayerPreferences(box, reporter);
    when(
      () => reporter.captureError(
        any<Object>(),
        any(),
        hint: any(named: 'hint'),
      ),
    ).thenAnswer((_) async {});
  });

  test('LRN-02: stored speed and volume are read back', () {
    when(() => box.get('videoRate')).thenReturn('1.75');
    when(() => box.get('videoVolume')).thenReturn('0.4');
    expect((preferences.rate, preferences.volume), (1.75, 0.4));
  });
  test('LRN-02: a missing or unusable value falls back to normal', () {
    when(() => box.get('videoRate')).thenReturn('9');
    when(() => box.get('videoVolume')).thenReturn(null);
    expect((preferences.rate, preferences.volume), (1, 1));
  });
  test('LRN-02: choices are written to the settings box', () async {
    when(() => box.put(any<dynamic>(), any())).thenAnswer((_) async {});
    await preferences.saveRate(2);
    await preferences.saveVolume(0.5);
    verify(() => box.put('videoRate', '2.0')).called(1);
    verify(() => box.put('videoVolume', '0.5')).called(1);
  });
  test('LRN-02: a storage failure is reported, not thrown', () async {
    when(() => box.get(any<dynamic>())).thenThrow(StateError('closed'));
    when(() => box.put(any<dynamic>(), any())).thenThrow(StateError('closed'));
    expect(preferences.rate, 1);
    await preferences.saveRate(2);
    verify(
      () => reporter.captureError(
        any<Object>(),
        any(),
        hint: any(named: 'hint'),
      ),
    ).called(2);
  });
}
