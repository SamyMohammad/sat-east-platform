import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/secure_screen/data/web_capture_logic.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';

void main() {
  late WebCaptureLogic logic;
  late List<bool> obscured;
  late List<CaptureEvent> events;

  setUp(() {
    logic = WebCaptureLogic();
    obscured = [];
    events = [];
    logic.obscured.listen(obscured.add);
    logic.captureEvents.listen(events.add);
  });

  tearDown(() => logic.dispose());

  test('SEC-05: blur obscures and focus reveals', () {
    logic
      ..onBlur(frameFocused: false)
      ..onFocus();

    expect(obscured, [true, false]);
  });

  test('SEC-05: blur caused by an iframe is ignored', () {
    logic.onBlur(frameFocused: true);

    expect(obscured, isEmpty);
  });

  test('SEC-05: hidden tab obscures until visible again', () {
    logic
      ..onVisibilityChange(hidden: true)
      ..onVisibilityChange(hidden: false);

    expect(obscured, [true, false]);
  });

  test('SEC-05: focus alone does not reveal a hidden tab', () {
    logic
      ..onVisibilityChange(hidden: true)
      ..onFocus();

    expect(obscured, [true]);
  });

  test('SEC-05: repeated blur publishes once', () {
    logic
      ..onBlur(frameFocused: false)
      ..onBlur(frameFocused: false);

    expect(obscured, [true]);
  });

  test('SEC-05: PrintScreen emits a printscreen event', () {
    expect(logic.onKeyUp('PrintScreen'), isTrue);

    expect(events, [const CaptureEvent(CaptureKind.printscreen)]);
  });

  test('SEC-05: other keys emit nothing', () {
    expect(logic.onKeyUp('a'), isFalse);

    expect(events, isEmpty);
  });

  test('SEC-05: blur is never reported as a capture event', () {
    logic.onBlur(frameFocused: false);

    expect(events, isEmpty);
  });

  test('SEC-05: reset reveals content', () {
    logic
      ..onBlur(frameFocused: false)
      ..reset();

    expect(obscured, [true, false]);
  });
}
