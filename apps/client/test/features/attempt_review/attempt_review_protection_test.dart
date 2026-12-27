import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/attempt_review/data/models/attempt_review_model.dart';
import 'package:sat_east_client/features/attempt_review/presentation/cubit/attempt_review_cubit.dart';
import 'package:sat_east_client/features/attempt_review/presentation/cubit/attempt_review_state.dart';
import 'package:sat_east_client/features/attempt_review/presentation/screens/attempt_review_screen.dart';
import 'package:sat_east_client/shared/widgets/protected_content.dart';
import 'package:sat_east_client/shared/widgets/tiled_watermark.dart';

import 'review_fixture.dart';

class _Secure extends MockCubit<SecureScreenState>
    implements SecureScreenCubit {}

class _Review extends MockCubit<AttemptReviewState>
    implements AttemptReviewCubit {}

Future<void> _pump(WidgetTester tester, SecureScreenState state) async {
  final secure = _Secure();
  whenListen(
    secure,
    const Stream<SecureScreenState>.empty(),
    initialState: state,
  );
  final review = _Review();
  whenListen(
    review,
    const Stream<AttemptReviewState>.empty(),
    initialState: AttemptReviewLoaded(attemptReviewFromJson(reviewPayload())),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SecureScreenScope(
          cubit: secure,
          child: BlocProvider<AttemptReviewCubit>.value(
            value: review,
            child: const AttemptReviewView(attemptId: 'a1'),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('SEC-13: a failed protection state hides the report', (
    tester,
  ) async {
    await _pump(
      tester,
      const SecureScreenState(
        enabled: true,
        protection: ProtectionStatus.failed,
      ),
    );
    expect(find.text(ProtectedContent.unprotectedTitle), findsOneWidget);
    expect(find.text('Question 1').hitTestable(), findsNothing);
    final shown = tester.widget<Visibility>(
      find.ancestor(
        of: find.text('Question 1', skipOffstage: false),
        matching: find.byType(Visibility, skipOffstage: false),
      ),
    );
    expect(shown.visible, isFalse);
  });

  testWidgets('SEC-05: the report carries the student watermark', (
    tester,
  ) async {
    await _pump(
      tester,
      const SecureScreenState(enabled: true, watermark: 'Sara Ali · ABCDEF'),
    );
    expect(find.byType(TiledWatermark), findsOneWidget);
  });
}
