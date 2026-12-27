import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_state.dart';

enum _Refresh { manual, resume, cooldown }

class TopicCubit extends Cubit<TopicState> {
  TopicCubit(this._repository, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(const TopicLoading());

  static const _minCooldownRetry = Duration(seconds: 30);
  static const _maxCooldownRetry = Duration(minutes: 4);
  static const _resumeRefreshAfter = Duration(minutes: 3);

  /// Failures that trying again cannot fix: they replace the topic.
  static const Set<String> _terminalErrors = {
    ErrorCodes.accessExpired,
    ErrorCodes.notEnrolled,
    ErrorCodes.topicLocked,
    ErrorCodes.deviceRevoked,
    ErrorCodes.notAuthenticated,
  };

  final TopicRepository _repository;
  final DateTime Function() _now;
  int _loadVersion = 0;
  String? _topicId;
  Timer? _cooldownRefresh;
  DateTime? _cooldownRetryAt;
  Duration _nextCooldownRetry = _minCooldownRetry;
  DateTime? _cooldownEndsAt;
  DateTime? _awaySince;
  bool _hidden = false;
  bool Function()? _isVisible;

  /// Tells the cubit whether its page is on screen; null means always.
  // A callback the page hands over, not a property anyone reads back.
  // ignore: use_setters_to_change_properties
  void setRefreshVisibility(bool Function()? isVisible) {
    _isVisible = isVisible;
  }

  /// [active]: the app has input focus. [hidden]: it is off screen, which
  /// stops the cooldown timer; an unfocused window that still shows keeps it.
  void setAppActive({required bool active, bool hidden = false}) {
    if (isClosed) return;
    final wasHidden = _hidden;
    _hidden = hidden;
    if (!active) {
      _awaySince ??= _now();
      if (hidden) {
        _cooldownRefresh?.cancel();
      } else if (wasHidden) {
        // Deferred, so a resume that follows reloads instead of this.
        _scheduleCooldown(deferOverdue: true);
      }
      return;
    }
    final awaySince = _awaySince;
    _awaySince = null;
    final topicId = _topicId;
    if (awaySince == null || topicId == null || !_canRefresh) return;
    if (_now().difference(awaySince) >= _resumeRefreshAfter) {
      unawaited(_load(topicId, _Refresh.resume));
    } else {
      _scheduleCooldown();
    }
  }

  bool get _canRefresh => !_hidden && (_isVisible?.call() ?? true);

  Future<void> load(String topicId) => _load(topicId, _Refresh.manual);

  Future<void> _load(String topicId, _Refresh refresh) async {
    if (isClosed) return;
    _cooldownRefresh?.cancel();
    final sameTopic = _topicId == topicId;
    if (!sameTopic) {
      _cooldownEndsAt = null;
      _resetCooldownBackoff();
    }
    _topicId = topicId;
    final version = ++_loadVersion;
    if (!sameTopic || state is! TopicLoaded) emit(const TopicLoading());
    final result = await _repository.getTopic(topicId);
    if (isClosed || version != _loadVersion) return;
    switch (result) {
      case Success(:final value):
        final endsAt = switch (value.quiz) {
          QuizCooldown(:final availableAt) => availableAt,
          _ => null,
        };
        if (endsAt == null || endsAt != _cooldownEndsAt) {
          _resetCooldownBackoff();
        } else if (refresh == _Refresh.cooldown && !endsAt.isAfter(_now())) {
          // The device clock is ahead: the server still says later.
          _backOffCooldown();
        }
        _cooldownEndsAt = endsAt;
        emit(TopicLoaded(value));
        _scheduleCooldown();
      case Failure(:final error):
        if (refresh == _Refresh.manual ||
            state is! TopicLoaded ||
            _terminalErrors.contains(error.code)) {
          emit(TopicFailed(error));
        } else {
          if (refresh == _Refresh.cooldown) _backOffCooldown();
          _scheduleCooldown(deferOverdue: refresh == _Refresh.resume);
        }
    }
  }

  void _resetCooldownBackoff() {
    _cooldownRetryAt = null;
    _nextCooldownRetry = _minCooldownRetry;
  }

  void _backOffCooldown() {
    _cooldownRetryAt = _now().add(_nextCooldownRetry);
    final doubled = _nextCooldownRetry * 2;
    _nextCooldownRetry = doubled > _maxCooldownRetry
        ? _maxCooldownRetry
        : doubled;
  }

  void _scheduleCooldown({bool deferOverdue = false}) {
    _cooldownRefresh?.cancel();
    if (_hidden) return;
    final availableAt = switch (state) {
      TopicLoaded(
        topic: TopicDetail(
          quiz: QuizCooldown(:final availableAt),
        ),
      ) =>
        availableAt,
      _ => null,
    };
    if (availableAt == null) return;
    final retryAt = _cooldownRetryAt;
    final target = retryAt != null && retryAt.isAfter(availableAt)
        ? retryAt
        : availableAt;
    final delay = target.difference(_now());
    _cooldownRefresh = Timer(
      deferOverdue && delay <= Duration.zero ? _minCooldownRetry : delay,
      () {
        if (!_canRefresh || isClosed) return;
        final topicId = _topicId;
        if (topicId == null) return;
        _cooldownRetryAt = _now().add(_minCooldownRetry);
        unawaited(_load(topicId, _Refresh.cooldown));
      },
    );
  }

  @override
  Future<void> close() {
    _cooldownRefresh?.cancel();
    _isVisible = null;
    return super.close();
  }
}
