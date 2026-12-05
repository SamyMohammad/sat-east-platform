/// Student mock hub screens, imported only `deferred as` by `app_router.dart`
/// so they stay out of `main.dart.js` (ADR-011).
library;

import 'package:flutter/widgets.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_hub_screen.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_pre_exam_screen.dart';

Widget mockHub() => const MockHubScreen();

Widget mockPreExam() => const MockPreExamScreen();
