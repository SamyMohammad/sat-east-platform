import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/tiled_watermark.dart';

/// Wraps paid content (video, notes, questions). For a signed-in student it
/// hides the content while the device reports a capture risk (window out of
/// focus, PrintScreen, recording), takes it out of focus meanwhile, and can
/// lay the tiled watermark over it.
/// Teachers, signed-out screens and tests without a `SecureScreenScope` see
/// the child untouched. The child stays mounted either way, so its state and
/// platform views survive the overlay.
///
/// Where the platform must confirm protection (Windows, SEC-13) the child is
/// not painted at all, and is out of semantics, pointer and focus, until the
/// first successful read-back; if it fails, a cover offers "Try again".
class ProtectedContent extends StatefulWidget {
  const ProtectedContent({
    required this.child,
    this.watermark = false,
    this.examClockRunning = false,
    super.key,
  });

  final Widget child;

  /// A timed quiz or mock: the cover hides the exam bar, so it says the
  /// clock still runs.
  final bool examClockRunning;

  /// Overlay the student's `name · short_id` over the content.
  final bool watermark;

  static const hiddenTitle = 'Content hidden';
  static const hiddenBody =
      'Return to this window and stop any screen capture to continue.';
  static const securingLabel = 'Securing this screen';
  static const unprotectedTitle = 'Screen protection is off';
  static const unprotectedBody =
      'Content stays hidden until screen protection is on. '
      'Try again to continue.';
  static const retryLabel = 'Try again';
  static const recoveryHint =
      'Close screen recording or remote desktop apps, then restart the app.';
  static const examClockNote = 'Your exam clock is still running.';

  @override
  State<ProtectedContent> createState() => _ProtectedContentState();
}

class _ProtectedContentState extends State<ProtectedContent> {
  SecureScreenCubit? _cubit;
  bool _menuBlocked = false;
  bool _covered = false;

  /// Marks where the child's focusable widgets live, so focus can be handed
  /// back to them after a cover (excluding focus drops an autofocus request).
  final _anchor = FocusNode(
    debugLabel: 'ProtectedContent',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// What the child had focused when it was last covered.
  FocusNode? _lastFocus;

  /// Protected widgets alive at once; the browser menu returns after the last.
  static int _blockers = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit = SecureScreenScope.maybeOf(context);
    _setMenuBlocked(blocked: _cubit?.state.enabled ?? false);
    _covered = _cubit?.state.covered ?? false;
  }

  @override
  void dispose() {
    _setMenuBlocked(blocked: false);
    _anchor.dispose();
    super.dispose();
  }

  /// Read before the cover takes the child out of focus. The scope keeps it
  /// even when the window losing focus has already moved the primary focus.
  void _rememberFocus() {
    final focused = _anchor.enclosingScope?.focusedChild;
    _lastFocus = focused != null && focused.ancestors.contains(_anchor)
        ? focused
        : null;
  }

  /// The child was out of focus while covered, so whatever it had focused lost
  /// it, and an autofocus request made then (a question's keyboard shortcuts)
  /// was dropped. When nothing else holds focus, give it back, or else to the
  /// child's first focusable widget.
  void _restoreFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final last = _lastFocus;
      _lastFocus = null;
      final primary = FocusManager.instance.primaryFocus;
      if (primary != null && primary is! FocusScopeNode) return;
      final target = last != null && _anchor.descendants.contains(last)
          ? last
          : _anchor.traversalDescendants.firstOrNull;
      target?.requestFocus();
    });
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
      listenWhen: (previous, next) =>
          previous.enabled != next.enabled || previous.covered != next.covered,
      listener: (context, state) {
        _setMenuBlocked(blocked: state.enabled);
        final wasCovered = _covered;
        _covered = state.covered;
        if (!wasCovered && _covered) _rememberFocus();
        if (wasCovered && !_covered) _restoreFocus();
      },
      builder: (context, state) {
        final blocked = state.contentBlocked;
        return Stack(
          fit: StackFit.passthrough,
          children: [
            // Always the same wrappers, so the child's state survives a
            // block. A hidden Visibility skips painting the child, drops its
            // semantics and hit testing, and takes it out of focus, without
            // adding a compositing layer while it is shown.
            ExcludeSemantics(
              excluding: state.obscured,
              // The overlay leaves the child painted, so only this takes its
              // keys away.
              child: ExcludeFocus(
                excluding: state.enabled && state.obscured,
                child: Visibility(
                  visible: !blocked,
                  maintainState: true,
                  maintainAnimation: true,
                  maintainSize: true,
                  child: Focus(focusNode: _anchor, child: widget.child),
                ),
              ),
            ),
            if (!blocked &&
                state.enabled &&
                widget.watermark &&
                state.watermark != null)
              Positioned.fill(child: TiledWatermark(text: state.watermark!)),
            if (!blocked && state.enabled && state.obscured)
              const Positioned.fill(child: _HiddenOverlay()),
            if (blocked)
              Positioned.fill(
                child: _BlockedCover(
                  failed: state.protection == ProtectionStatus.failed,
                  showHint: state.retriesKeepFailing,
                  examClockRunning: widget.examClockRunning,
                  onRetry: cubit.retry,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Opaque cover while protection is unconfirmed: a quiet loader, or the
/// failure with a retry. Short containers (a 16:9 video at phone width) get a
/// compact layout, and anything still too tall scrolls instead of overflowing.
class _BlockedCover extends StatelessWidget {
  const _BlockedCover({
    required this.failed,
    required this.showHint,
    required this.examClockRunning,
    required this.onRetry,
  });

  final bool failed;
  final bool showHint;
  final bool examClockRunning;
  final VoidCallback onRetry;

  static const double _maxWidth = 320;
  static const double _compactBelow = 260;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.appColors.surface,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < _compactBelow;
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(compact ? AppSpace.s2 : AppSpace.s4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxWidth),
              child: failed
                  ? _Failed(
                      onRetry: onRetry,
                      compact: compact,
                      showHint: showHint,
                      examClockRunning: examClockRunning,
                    )
                  : const _Securing(),
            ),
          ),
        );
      },
    ),
  );
}

class _Securing extends StatelessWidget {
  const _Securing();

  @override
  Widget build(BuildContext context) => Semantics(
    label: ProtectedContent.securingLabel,
    child: const Center(
      child: SizedBox.square(
        dimension: AppSize.spinner,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

class _Failed extends StatelessWidget {
  const _Failed({
    required this.onRetry,
    required this.compact,
    required this.showHint,
    required this.examClockRunning,
  });

  final VoidCallback onRetry;
  final bool compact;
  final bool showHint;
  final bool examClockRunning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) ...[
            Icon(AppIcons.locked, size: AppSize.statusIcon, color: colors.ink),
            const SizedBox(height: AppSpace.s3),
          ],
          Text(
            ProtectedContent.unprotectedTitle,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.s1),
          Text(
            ProtectedContent.unprotectedBody,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          if (examClockRunning) ...[
            const SizedBox(height: AppSpace.s2),
            Text(
              ProtectedContent.examClockNote,
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
          ],
          SizedBox(height: compact ? AppSpace.s2 : AppSpace.s4),
          LoadingButton(
            label: ProtectedContent.retryLabel,
            icon: AppIcons.retry,
            onPressed: onRetry,
          ),
          // Below the button, so a short cover keeps "Try again" in view.
          if (showHint) ...[
            const SizedBox(height: AppSpace.s3),
            Text(
              ProtectedContent.recoveryHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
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

/// Controls that act on protected content but sit outside it (a video's bar):
/// no pointer, focus or semantics while the cover is up.
class ProtectedControls extends StatelessWidget {
  const ProtectedControls({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cubit = SecureScreenScope.maybeOf(context);
    if (cubit == null) return child;
    return BlocSelector<SecureScreenCubit, SecureScreenState, bool>(
      bloc: cubit,
      selector: (state) => state.covered,
      builder: (context, covered) => ExcludeFocus(
        excluding: covered,
        child: IgnorePointer(
          ignoring: covered,
          child: ExcludeSemantics(excluding: covered, child: child),
        ),
      ),
    );
  }
}
