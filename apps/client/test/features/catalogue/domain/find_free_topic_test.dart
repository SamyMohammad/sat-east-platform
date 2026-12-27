import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/catalogue/data/models/catalogue_course_model.dart';
import 'package:sat_east_client/features/catalogue/data/models/course_page_model.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/check_course_preview.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/find_free_topic.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/free_topic_cubit.dart';

import '../catalogue_fixtures.dart';

void main() {
  late FakeCatalogueRepository catalogue;
  late FakePreviewMapRepository maps;

  setUp(() {
    catalogue = FakeCatalogueRepository()
      ..catalogue = Success([catalogueCourseFromJson(coursePayload)])
      ..page = Success(coursePageFromJson(pagePayload));
    maps = FakePreviewMapRepository();
  });

  FindFreeTopic find() => FindFreeTopic(catalogue, CheckCoursePreview(maps));

  Future<String?> offered() async {
    final cubit = FreeTopicCubit(find());
    addTearDown(cubit.close);
    await cubit.load();
    return cubit.state;
  }

  test('CRS-06: offers the course whose free topic may be previewed', () async {
    expect(await offered(), 'sat-math');
  });

  test('CRS-06: offers nothing without a free topic', () async {
    catalogue.page = Success(
      coursePageFromJson({...pagePayload, 'units': <Object?>[]}),
    );

    expect(await offered(), isNull);
  });

  test('CRS-06: offers nothing for an empty catalogue', () async {
    catalogue.catalogue = const Success([]);

    expect(await offered(), isNull);
  });

  test('CRS-06: a catalogue failure offers nothing', () async {
    catalogue.catalogue = const Failure(AppError(ErrorCodes.network));

    final result = await find()();
    expect((result as Failure<String?>).error.code, ErrorCodes.network);
    expect(await offered(), isNull);
  });

  test('CRS-06: a course page failure offers nothing', () async {
    catalogue.page = const Failure(AppError(ErrorCodes.network));

    expect(await offered(), isNull);
  });

  test('CRS-06: a preview lookup failure offers nothing', () async {
    maps.result = const Failure(AppError(ErrorCodes.network));

    expect(await offered(), isNull);
  });
}
