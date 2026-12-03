import 'package:bloc_test/bloc_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_cubit.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_state.dart';

class FakeCourseMapCubit extends MockCubit<CourseMapState>
    implements CourseMapCubit {}

const completedMapTopic = MapTopic(
  id: 't1',
  slug: 'linear',
  title: 'Linear equations',
  sortLabel: '1.1',
  isFreePreview: true,
  status: TopicStatus.completed,
  lockReason: null,
);
const openMapTopic = MapTopic(
  id: 't2',
  slug: 'systems',
  title: 'Systems',
  sortLabel: '1.2',
  isFreePreview: false,
  status: TopicStatus.open,
  lockReason: null,
);
const lockedMapTopic = MapTopic(
  id: 't3',
  slug: 'quadratics',
  title: 'Quadratics',
  sortLabel: '2.1',
  isFreePreview: false,
  status: TopicStatus.locked,
  lockReason: PreviousQuiz('Systems'),
);

CourseMap courseMapFixture({
  ContinueTopic? continueTopic,
  List<MapUnit>? units,
}) => CourseMap(
  courseId: 'c1',
  slug: 'sat-math',
  title: 'SAT Math',
  continueTopic: continueTopic,
  units:
      units ??
      const [
        MapUnit(title: 'Algebra', topics: [completedMapTopic, openMapTopic]),
        MapUnit(title: null, topics: [lockedMapTopic]),
      ],
);

/// A course mid-way: two passed topics (one with a best score), the
/// continue topic, and a second unit locked behind it.
CourseMap currentMapFixture() => courseMapFixture(
  continueTopic: continueMapTopic,
  units: const [
    MapUnit(
      title: 'Algebra',
      topics: [
        MapTopic(
          id: 't0',
          slug: 'expressions',
          title: 'Expressions',
          sortLabel: '1.0',
          isFreePreview: false,
          status: TopicStatus.completed,
          lockReason: null,
        ),
        MapTopic(
          id: 't1',
          slug: 'linear',
          title: 'Linear equations',
          sortLabel: '1.1',
          isFreePreview: false,
          status: TopicStatus.completed,
          lockReason: null,
          bestScorePct: 92,
        ),
        openMapTopic,
      ],
    ),
    MapUnit(
      title: 'Advanced math',
      topics: [
        lockedMapTopic,
        MapTopic(
          id: 't4',
          slug: 'exponentials',
          title: 'Exponential functions',
          sortLabel: '2.2',
          isFreePreview: false,
          status: TopicStatus.locked,
          lockReason: PreviousQuiz('Quadratics'),
        ),
      ],
    ),
  ],
);

const continueMapTopic = ContinueTopic(
  topicId: 't2',
  slug: 'systems',
  title: 'Systems',
  unitTitle: 'Algebra',
);

FakeCourseMapCubit courseMapCubit(CourseMapState state) {
  final cubit = FakeCourseMapCubit();
  whenListen(cubit, const Stream<CourseMapState>.empty(), initialState: state);
  when(cubit.retry).thenAnswer((_) async {});
  return cubit;
}

CourseMap previewMapFixture({bool noFreeTopic = false}) => CourseMap(
  courseId: 'c1',
  slug: 'sat-math',
  title: 'SAT Math',
  access: CourseAccess.preview,
  continueTopic: null,
  units: [
    MapUnit(
      title: 'Algebra',
      topics: [
        if (!noFreeTopic)
          const MapTopic(
            id: 'free',
            slug: 'linear',
            title: 'Linear equations',
            sortLabel: '1.1',
            isFreePreview: true,
            status: TopicStatus.open,
            lockReason: null,
          ),
        const MapTopic(
          id: 'paid',
          slug: 'systems',
          title: 'Systems',
          sortLabel: '1.2',
          isFreePreview: false,
          status: TopicStatus.locked,
          lockReason: NeedsAccess(),
        ),
        const MapTopic(
          id: 'paid2',
          slug: 'quadratics',
          title: 'Quadratics',
          sortLabel: '1.3',
          isFreePreview: false,
          status: TopicStatus.locked,
          lockReason: NeedsAccess(),
        ),
      ],
    ),
  ],
);
