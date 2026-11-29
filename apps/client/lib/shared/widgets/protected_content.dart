import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/tiled_watermark.dart';

/// Wraps paid content (video, notes, questions). For a signed-in student it
/// hides the content while the device reports a capture risk (window out of
/// focus, PrintScreen, recording) and can lay the tiled watermark over it.
/// Teachers, signed-out screens and tests without a `SecureScreenScope` see
/// the child untouched. The child stays mounted either way, so its state and
/// platform views survive the overlay.
class ProtectedContent extends StatefulWidget {
  const ProtectedContent({
    required this.child,
    this.watermark = false,
    super.key,
  });

  final Widget child;

  /// Overlay the student's `name · short_id` over the content.
  final bool watermark;

  static const hiddenTitle = 'Content hidden';
  static const hiddenBody =
      'Return to this window and stop any screen capture to continue.';

  @override
  State<ProtectedContent> createState() => _ProtectedContentState();
}

class _ProtectedContentState extends State<ProtectedContent> {
  SecureScreenCubit? _cubit;
  bool _menuBlocked = false;

  /// Protected widgets alive at once; the browser menu returns after the last.
  static int _blockers = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit = SecureScreenScope.maybeOf(context);
    _setMenuBlocked(blocked: _cubit?.state.enabled ?? false);
  }

  @override
  void dispose() {
    _setMenuBlocked(blocked: false);
    super.dispose();
  }

  /// Right-click is off over protected content on web (SEC-05); it is
  /// restored when the last protected widget goes away.
  void _setMenuBlocked({required bool blocked}) {
    if (!kIsWeb || blocked == _menuBlocked) return;
    _menuBlocked = blocked;
    _blockers += blocked ? 1 : -1;
    if (blocked && _blockers == 1) {
      unawaited(BrowserContextMenu.disableContextMenu());
    } else if (!blocked && _blockers == 0) {
      unawaited(BrowserContextMenu.enableContextMenu());
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _cubit;
    if (cubit == null) return widget.child;
    return BlocConsumer<SecureScreenCubit, SecureScreenState>(
      bloc: cubit,
      listenWhen: (previous, next) => previous.enabled != next.enabled,
      listener: (context, state) => _setMenuBlocked(blocked: state.enabled),
      builder: (context, state) => Stack(
        fit: StackFit.passthrough,
        children: [
          ExcludeSemantics(excluding: state.obscured, child: widget.child),
          if (state.enabled && widget.watermark && state.watermark != null)
            Positioned.fill(child: TiledWatermark(text: state.watermark!)),
          if (state.enabled && state.obscured)
            const Positioned.fill(child: _HiddenOverlay()),
        ],
      ),
    );
  }
}

class _HiddenOverlay extends StatelessWidget {
  const _HiddenOverlay();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        // Opaque enough that nothing is legible even where a platform view
        // ignores the blur.
        child: ColoredBox(
          color: scheme.surface.withValues(alpha: 0.96),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s6),
              child: Semantics(
                liveRegion: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      AppIcons.hidePassword,
                      size: 32,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: AppSpace.s3),
                    Text(
                      ProtectedContent.hiddenTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.s1),
                    Text(
                      ProtectedContent.hiddenBody,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
