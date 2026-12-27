import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';

/// One submit asked for before the captcha token arrived. It runs once when
/// the token comes; an edited field, a failed check or leaving drops it.
class PendingSubmit extends ChangeNotifier {
  PendingSubmit({
    required this.captcha,
    required this.fields,
    required this.onToken,
  }) {
    captcha.addListener(_onCaptcha);
    for (final field in fields) {
      field.addListener(_onField);
    }
  }

  final CaptchaController captcha;
  final List<TextEditingController> fields;
  final VoidCallback onToken;

  /// The field texts at [wait]; null when nothing is pending.
  List<String>? _texts;

  bool get waiting => _texts != null;

  List<String> get _current => [for (final field in fields) field.text];

  void wait() {
    if (waiting || captcha.status == CaptchaStatus.failed) return;
    _texts = _current;
    notifyListeners();
  }

  void _cancel() {
    _texts = null;
    notifyListeners();
  }

  void _onCaptcha() {
    if (!waiting) return;
    if (captcha.status == CaptchaStatus.failed) {
      _cancel();
    } else if (captcha.hasToken) {
      // Cleared first: the token is submitted at most once.
      _cancel();
      onToken();
    }
  }

  // Controllers also notify for the cursor, so compare the text.
  void _onField() {
    final texts = _texts;
    if (texts != null && !listEquals(texts, _current)) _cancel();
  }

  @override
  void dispose() {
    captcha.removeListener(_onCaptcha);
    for (final field in fields) {
      field.removeListener(_onField);
    }
    super.dispose();
  }
}

/// The line under a button while a [PendingSubmit] waits.
class PendingSubmitNotice extends StatelessWidget {
  const PendingSubmitNotice(this.pending, {super.key});

  final PendingSubmit pending;

  static const message = 'Finishing the security check…';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: pending,
    builder: (context, _) => pending.waiting
        ? Semantics(
            liveRegion: true,
            child: const Text(message, textAlign: TextAlign.center),
          )
        : const SizedBox.shrink(),
  );
}
