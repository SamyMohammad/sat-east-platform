import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/web_only_screen.dart';

import 'auth_screen_harness.dart';

void main() {
  for (final (name, size) in viewports) {
    testWidgets('A2: WebOnlyScreen at $name shows the message and signs out', (
      tester,
    ) async {
      final cubit = mockCubit(
        const AuthSignedIn(
          AppUser(id: 't1', email: 't@b.co', role: UserRole.assistant),
        ),
      );
      await pumpAuthScreen(
        tester,
        cubit: cubit,
        screen: const WebOnlyScreen(),
        path: '/web-only',
        size: size,
      );

      expect(
        find.text('Please use the website for the teacher area'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(loadingButton('Sign out'));
      await tester.pump();

      verify(cubit.signOut).called(1);
    });
  }
}
