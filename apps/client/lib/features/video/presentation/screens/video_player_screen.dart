import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/student_shortcuts.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/video/surface_video_engine.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/services/next_step.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_lesson_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';
import 'package:sat_east_client/features/video/presentation/video_copy.dart';
import 'package:sat_east_client/features/video/presentation/widgets/fullscreen_stage.dart';
import 'package:sat_east_client/features/video/presentation/widgets/keep_awake_while_playing.dart';
import 'package:sat_east_client/features/video/presentation/widgets/moving_watermark.dart';
import 'package:sat_east_client/features/video/presentation/widgets/native_video_surface.dart';
import 'package:sat_east_client/features/video/presentation/widgets/player_keys.dart';
import 'package:sat_east_client/features/video/presentation/widgets/video_controls.dart';
import 'package:sat_east_client/features/video/presentation/widgets/video_end_card.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/locked_content.dart';
import 'package:sat_east_client/shared/widgets/protected_content.dart';

/// Replaces only the platform view in VM widget tests.
typedef VideoSurfaceBuilder = Widget Function(BuildContext, String);

class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({
    required this.topicId,
    required this.assetId,
    this.surfaceBuilder,
    this.onPrepareExit,
    super.key,
  });
  final String topicId;
  final String assetId;
  final VideoSurfaceBuilder? surfaceBuilder;
  final ValueChanged<Future<void> Function()>? onPrepareExit;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  late final VideoPlayerCubit _cubit;
  late final VideoLessonCubit _lesson;
  final _random = Random();
  @override
  void initState() {
    super.initState();
    _cubit = getIt<VideoPlayerCubit>();
    _lesson = getIt<VideoLessonCubit>();
    widget.onPrepareExit?.call(_cubit.close);
    unawaited(_cubit.load(widget.assetId));
    unawaited(_lesson.load(widget.topicId));
  }

  @override
  void didUpdateWidget(VideoPlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.assetId != oldWidget.assetId) {
      unawaited(_cubit.load(widget.assetId));
      unawaited(_lesson.load(widget.topicId));
    }
  }

  @override
  void dispose() {
    unawaited(_cubit.close());
    unawaited(_lesson.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _cubit,
    child: VideoPlayerView(
      topicId: widget.topicId,
      assetId: widget.assetId,
      lesson: _lesson,
      random: _random,
      surfaceBuilder: widget.surfaceBuilder,
    ),
  );
}

class VideoPlayerView extends StatefulWidget {
  const VideoPlayerView({
    required this.topicId,
    required this.random,
    this.assetId = '',
    this.lesson,
    this.surfaceBuilder,
    this.startTimer = Timer.new,
    super.key,
  });
  final String topicId;
  final String assetId;

  /// Null shows the page without the topic's name and next step.
  final VideoLessonCubit? lesson;
  final Random random;
  final VideoSurfaceBuilder? surfaceBuilder;

  /// Fades the full screen controls.
  final StartTimer startTimer;
  @override
  State<VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends State<VideoPlayerView> {
  final _portal = OverlayPortalController();
  final GlobalKey<State<StatefulWidget>> _surfaceKey = GlobalKey();
  final GlobalKey<State<StatefulWidget>> _watermarkKey = GlobalKey();
  final _playerFocus = FocusNode(debugLabel: 'VideoPlayer');

  /// The speed menu is open: Escape is its own.
  bool _menuOpen = false;

  /// Full screen is a borderless window on Windows, where nothing else answers
  /// Escape. A global handler, not a focus shortcut: a click on the video or a
  /// control moves focus away, and Escape must still work. A browser handles
  /// its own Escape, and phones have no such key.
  static bool get _escapeLeavesFullscreen =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        !_menuOpen) {
      final cubit = context.read<VideoPlayerCubit>();
      if (cubit.state case VideoPlayerReady(fullscreen: true)) {
        unawaited(cubit.toggleFullscreen());
      }
    }
    // Never consumed: an open menu or dialog still gets its Escape.
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (_escapeLeavesFullscreen) HardwareKeyboard.instance.addHandler(_onKey);
    // Capture protection not confirmed yet (SEC-13): never start hidden.
    context.read<VideoPlayerCubit>().setContentHidden(
      hidden: SecureScreenScope.maybeOf(context)?.state.contentBlocked ?? false,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncFullscreen(context.read<VideoPlayerCubit>().state);
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _playerFocus.dispose();
    super.dispose();
  }

  void _syncFullscreen(VideoPlayerState state) {
    final full = state is VideoPlayerReady && state.fullscreen;
    final changed = full != _portal.isShowing;
    full ? _portal.show() : _portal.hide();
    if (!changed) return;
    // A menu left open with the other layout never reports closing.
    _menuOpen = false;
    // The player moved to the other layout: its keys must keep working.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playerFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final secure = SecureScreenScope.maybeOf(context);
    final view = KeepAwakeWhilePlaying(child: _view(context));
    if (secure == null) return view;
    return BlocListener<SecureScreenCubit, SecureScreenState>(
      bloc: secure,
      listenWhen: (previous, next) =>
          previous.contentBlocked != next.contentBlocked,
      listener: (context, state) => context
          .read<VideoPlayerCubit>()
          .setContentHidden(hidden: state.contentBlocked),
      child: view,
    );
  }

  /// The topic, as the label says: a video opened from Home or an address has
  /// the course underneath instead.
  void _backToTopic() => navigateBack(GoRouter.of(context), (
    location: AppRoutes.topic(widget.topicId),
    label: VideoCopy.back,
  ), blocked: false);

  /// Replaces this video with the next step. Pushed from the topic, the topic
  /// stays behind it; otherwise Back goes there by address.
  void _openNext(String location, {Object? extra}) {
    final router = GoRouter.of(context);
    if (router.routerDelegate.currentConfiguration.lastOrNull
        is ImperativeRouteMatch) {
      unawaited(router.pushReplacement<void>(location, extra: extra));
    } else {
      router.go(location, extra: extra);
    }
  }

  Widget _view(BuildContext context) =>
      BlocListener<VideoPlayerCubit, VideoPlayerState>(
        listener: (_, state) => _syncFullscreen(state),
        listenWhen: (previous, next) =>
            (previous is VideoPlayerReady && previous.fullscreen) !=
            (next is VideoPlayerReady && next.fullscreen),
        // The server just counted the video: the next step has moved on.
        child: BlocListener<VideoPlayerCubit, VideoPlayerState>(
          listenWhen: (previous, next) =>
              previous is VideoPlayerReady &&
              next is VideoPlayerReady &&
              !previous.done &&
              next.done,
          listener: (_, _) {
            final lesson = widget.lesson;
            if (lesson != null) unawaited(lesson.load(widget.topicId));
          },
          child: OverlayPortal(
            overlayLocation: OverlayChildLocation.rootOverlay,
            controller: _portal,
            overlayChildBuilder: (context) => Positioned.fill(
              child: Material(
                color: context.appColors.examBar,
                child: SafeArea(child: _player(context, fullscreen: true)),
              ),
            ),
            child: Scaffold(
              appBar: AppBar(
                title: _title(),
                leading: BackButton(onPressed: _backToTopic),
                actions: [_watched()],
              ),
              body: BlocBuilder<VideoPlayerCubit, VideoPlayerState>(
                buildWhen: (previous, next) =>
                    previous.runtimeType != next.runtimeType ||
                    previous is VideoPlayerLoading ||
                    (previous is VideoPlayerReady &&
                        next is VideoPlayerReady &&
                        (previous.fullscreen != next.fullscreen ||
                            previous.playback != next.playback)),
                builder: (context, state) => switch (state) {
                  VideoPlayerError(:final code) => SingleChildScrollView(
                    primary: true,
                    padding:
                        pageGutters(context, horizontalOnly: true) +
                        const EdgeInsets.all(AppSpace.s4),
                    child: LockedContent.handles(code)
                        ? LockedContent(
                            code: code,
                            noun: 'this video',
                            onBack: _backToTopic,
                          )
                        : ErrorRetry(
                            title: VideoCopy.error(code),
                            message: '',
                            retryLabel: VideoCopy.retryLabel(code),
                            onRetry: () => unawaited(
                              context.read<VideoPlayerCubit>().retry(),
                            ),
                          ),
                  ),
                  VideoPlayerReady(fullscreen: true) => const SizedBox.expand(),
                  VideoPlayerReady() || VideoPlayerLoading() => Padding(
                    padding: pageGutters(context, horizontalOnly: true),
                    child: _player(context, fullscreen: false),
                  ),
                },
              ),
            ),
          ),
        ),
      );

  Widget _title() {
    final lesson = widget.lesson;
    if (lesson == null) return const Text(VideoCopy.title);
    return BlocBuilder<VideoLessonCubit, TopicDetail?>(
      bloc: lesson,
      builder: (_, topic) => Text(
        topic?.title ?? VideoCopy.title,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _watched() => BlocSelector<VideoPlayerCubit, VideoPlayerState, bool>(
    selector: (state) => state is VideoPlayerReady && state.done,
    builder: (context, done) {
      Widget mark(TopicDetail? topic) =>
          done ||
              (topic?.videos.any(
                    (video) => video.assetId == widget.assetId && video.done,
                  ) ??
                  false)
          ? const Padding(
              padding: EdgeInsets.only(right: AppSpace.s4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.stepDone),
                  SizedBox(width: AppSpace.s1),
                  Text(VideoCopy.watched),
                ],
              ),
            )
          : const SizedBox.shrink();
      final lesson = widget.lesson;
      if (lesson == null) return mark(null);
      return BlocBuilder<VideoLessonCubit, TopicDetail?>(
        bloc: lesson,
        builder: (_, topic) => mark(topic),
      );
    },
  );

  Widget _endCard() => BlocSelector<VideoPlayerCubit, VideoPlayerState, bool>(
    selector: (state) =>
        state is VideoPlayerReady && state.status == EngineStatus.ended,
    builder: (context, ended) {
      if (!ended) return const SizedBox.shrink();
      Widget card(TopicDetail? topic) {
        final id = widget.topicId;
        final (label, onNext) = switch (topic == null
            ? null
            : stepAfterVideo(topic, widget.assetId)) {
          VideoStep(:final video) => (
            VideoCopy.nextVideo,
            () => _openNext(AppRoutes.video(id, video.assetId)),
          ),
          NotesStep(:final note) => (
            VideoCopy.readNotes,
            () => _openNext(AppRoutes.notes(id, note.assetId)),
          ),
          PracticeStep() => (
            VideoCopy.startPractice,
            () => _openNext(AppRoutes.practice(id), extra: topic!.title),
          ),
          _ => (VideoCopy.back, _backToTopic),
        };
        return VideoEndCard(
          onWatchAgain: context.read<VideoPlayerCubit>().replay,
          nextLabel: label,
          onNext: onNext,
        );
      }

      final lesson = widget.lesson;
      if (lesson == null) return card(null);
      return BlocBuilder<VideoLessonCubit, TopicDetail?>(
        bloc: lesson,
        builder: (_, topic) => card(topic),
      );
    },
  );

  static bool _isPlaying(VideoPlayerState state) =>
      state is VideoPlayerReady &&
      (state.status == EngineStatus.playing ||
          state.status == EngineStatus.buffering);

  Widget _saveNotice() =>
      BlocSelector<VideoPlayerCubit, VideoPlayerState, bool>(
        selector: (state) => state is VideoPlayerReady && state.saveFailed,
        builder: (context, failed) => failed
            ? ColoredBox(
                color: context.appColors.examBar,
                child: Semantics(
                  liveRegion: true,
                  child: SizedBox(
                    width: double.infinity,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.s1),
                      child: Text(
                        VideoCopy.saveFailed,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.appColors.onExamBar,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      );

  Widget _controls({ValueChanged<bool>? onMenuChanged}) {
    final cubit = context.read<VideoPlayerCubit>();
    final controls = BlocBuilder<VideoPlayerCubit, VideoPlayerState>(
      builder: (context, state) => state is! VideoPlayerReady
          ? const SizedBox.shrink()
          : VideoControls(
              status: state.status,
              positionS: state.positionS,
              durationS: state.durationS,
              rate: state.rate,
              volume: state.volume,
              muted: state.muted,
              fullscreen: state.fullscreen,
              onTogglePlay: () => unawaited(cubit.togglePlay()),
              onSeek: cubit.seek,
              onSetRate: cubit.setRate,
              onSetVolume: cubit.setVolume,
              onToggleMute: cubit.toggleMute,
              onToggleFullscreen: () => unawaited(cubit.toggleFullscreen()),
              onPointerDone: _playerFocus.requestFocus,
              onMenuChanged: (open) {
                _menuOpen = open;
                onMenuChanged?.call(open);
              },
            ),
    );
    return ProtectedControls(child: controls);
  }

  bool get _covered =>
      SecureScreenScope.maybeOf(context)?.state.covered ?? false;

  Widget _player(BuildContext context, {required bool fullscreen}) {
    final cubit = context.read<VideoPlayerCubit>();
    final state = cubit.state;
    final loading = state is VideoPlayerLoading;
    final viewType = state is VideoPlayerLoading
        ? state.viewType
        : cubit.viewType;
    final picture = Stack(
      key: _surfaceKey,
      fit: StackFit.expand,
      children: [
        if (widget.surfaceBuilder != null)
          widget.surfaceBuilder!(context, viewType ?? '')
        else if (cubit.engine case final SurfaceVideoEngine engine)
          NativeVideoSurface(source: engine.surface)
        else if (viewType != null)
          HtmlElementView(viewType: viewType),
        if (loading)
          const Padding(
            padding: EdgeInsets.all(AppSpace.s4),
            child: AppSkeleton(label: VideoCopy.loading),
          ),
      ],
    );
    final watermark = switch (state) {
      VideoPlayerReady(:final HlsPlayback playback) => MovingWatermark(
        key: _watermarkKey,
        text: playback.watermarkText,
        period: Duration(seconds: state.watermarkMoveS),
        random: widget.random,
      ),
      _ => null,
    };
    void tapPicture() {
      _playerFocus.requestFocus();
      unawaited(cubit.togglePlay());
    }

    void doubleTapPicture() {
      _playerFocus.requestFocus();
      unawaited(cubit.toggleFullscreen());
    }

    final Widget body;
    if (fullscreen) {
      body = ProtectedContent(
        child: ColoredBox(
          color: context.appColors.examBar,
          child: BlocSelector<VideoPlayerCubit, VideoPlayerState, bool>(
            selector: _isPlaying,
            builder: (context, playing) => FullscreenStage(
              playing: playing,
              playerFocus: _playerFocus,
              startTimer: widget.startTimer,
              picture: picture,
              onPictureTap: tapPicture,
              onPictureDoubleTap: doubleTapPicture,
              overlay: _endCard(),
              notice: _saveNotice(),
              controls: (onMenu) => _controls(onMenuChanged: onMenu),
              watermark: watermark,
            ),
          ),
        ),
      );
    } else {
      body = Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ProtectedContent(
                  child: ColoredBox(
                    color: context.appColors.examBar,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        picture,
                        if (!loading)
                          BlocSelector<
                            VideoPlayerCubit,
                            VideoPlayerState,
                            bool
                          >(
                            selector: _isPlaying,
                            builder: (_, playing) => PictureTapTarget(
                              playing: playing,
                              onTap: tapPicture,
                              onDoubleTap: doubleTapPicture,
                            ),
                          ),
                        _endCard(),
                        ?watermark,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (!loading) ...[_saveNotice(), _controls()],
        ],
      );
    }
    final keys = PlayerKeys(
      focusNode: _playerFocus,
      onTogglePlay: () {
        if (!_covered) unawaited(cubit.togglePlay());
      },
      onSeekBy: (delta) {
        if (_covered) return;
        if (cubit.state case final VideoPlayerReady ready) {
          cubit.seek(ready.positionS + delta);
        }
      },
      // Under the cover, full screen can only be left.
      onToggleFullscreen: () {
        if (!_covered || fullscreen) unawaited(cubit.toggleFullscreen());
      },
      onToggleMute: () {
        if (!_covered) cubit.toggleMute();
      },
      child: body,
    );
    // Full screen covers the app bar: Tab stays inside the player.
    return fullscreen ? FocusScope(child: keys) : keys;
  }
}
