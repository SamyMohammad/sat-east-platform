import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// The quiet unlock moment: axes, the rising curve drawing, a lock rising and
/// its shackle opening, from a hand-authored Lottie recoloured from the band
/// tokens. Plays once; shows the final frame under reduced motion. Decorative
/// and excluded from semantics: the caller states "Topic is open" in text.
class UnlockCelebration extends StatefulWidget {
  const UnlockCelebration({super.key, this.width = AppSize.unlockWidth});

  static const String asset = 'assets/animations/unlock.json';

  final double width;

  @override
  State<UnlockCelebration> createState() => _UnlockCelebrationState();
}

class _UnlockCelebrationState extends State<UnlockCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = AppMotion.resolve(context, AppMotion.celebration);
    _controller.duration = duration;
    if (duration == Duration.zero) {
      _controller.value = 1;
    } else if (!_started) {
      _started = true;
      unawaited(_controller.forward());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final height = widget.width * AppSize.unlockHeight / AppSize.unlockWidth;
    return ExcludeSemantics(
      child: SizedBox(
        width: widget.width,
        height: height,
        child: Lottie.asset(
          UnlockCelebration.asset,
          controller: _controller,
          repeat: false,
          fit: BoxFit.contain,
          delegates: LottieDelegates(
            values: [
              ValueDelegate.strokeColor(const [
                '**',
                'Accent Stroke',
              ], value: colors.bandAccent),
              ValueDelegate.color(const [
                '**',
                'Accent Fill',
              ], value: colors.bandAccent),
              ValueDelegate.color(const [
                '**',
                'Band Fill',
              ], value: colors.band),
            ],
          ),
        ),
      ),
    );
  }
}
