import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';

/// The topic around the video: its name and what comes next. The page works
/// without it, so the state is null until it loads and a failure keeps what
/// was there.
class VideoLessonCubit extends Cubit<TopicDetail?> {
  VideoLessonCubit(this._topics) : super(null);

  final TopicRepository _topics;
  int _generation = 0;

  Future<void> load(String topicId) async {
    if (isClosed) return;
    final generation = ++_generation;
    final result = await _topics.getTopic(topicId);
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        emit(value);
      case Failure(:final error):
        addError(error, StackTrace.current);
    }
  }
}
