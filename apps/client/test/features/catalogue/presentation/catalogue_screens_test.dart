import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_hues.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/catalogue/data/models/catalogue_course_model.dart';
import 'package:sat_east_client/features/catalogue/data/models/course_page_model.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/course_page_cubit.dart';
import 'package:sat_east_client/features/catalogue/presentation/screens/catalogue_screen.dart';
import 'package:sat_east_client/features/catalogue/presentation/screens/course_page_screen.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/purchase_status.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/icon_tile.dart';

import '../../auth/presentation/screens/auth_screen_harness.dart' as auth;
import '../catalogue_fixtures.dart';

Future<GoRouter> _pump(
  WidgetTester tester,
  FakeCatalogueRepository repository, {
  bool page = false,
  bool purchase = false,
  bool accessApp = false,
  AuthState state = const AuthSignedOut(),
  double width = 360,
  double scale = 1,
  bool load = true,
  FakePreviewMapRepository? maps,
  FakePurchaseStatus? purchaseStatus,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final catalogue = CatalogueCubit(repository);
  final course = coursePageCubit(
    repository,
    maps: maps,
    purchase: purchaseStatus,
  );
  addTearDown(catalogue.close);
  addTearDown(course.close);
  if (load) {
    if (page) {
      await course.load(
        'sat-math',
        signedIn: state is AuthSignedIn,
        purchaseEnabled: purchase && !accessApp,
      );
    } else {
      await catalogue.load();
    }
  }
  final router = GoRouter(
    initialLocation: page ? '/catalogue/sat-math' : '/catalogue',
    routes: [
      GoRoute(
        path: '/catalogue',
        builder: (_, _) => page
            ? const Scaffold(body: Text('browse destination'))
            : CatalogueView(enablePurchase: purchase, accessApp: accessApp),
      ),
      GoRoute(
        path: '/catalogue/:slug',
        builder: (_, _) => page
            ? CoursePageView(enablePurchase: purchase, accessApp: accessApp)
            : const Scaffold(body: Text('syllabus destination')),
      ),
      GoRoute(
        path: '/courses',
        builder: (_, state) => Scaffold(
          body: Text('preview:${state.uri.queryParameters['course']}'),
        ),
      ),
      for (final path in [
        '/activate',
        '/sign-in',
        '/sign-up',
        '/catalogue/sat-math/buy',
      ])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text('destination:$path')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: auth.mockCubit(state)),
        BlocProvider<CatalogueCubit>.value(value: catalogue),
        BlocProvider<CoursePageCubit>.value(value: course),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

FakeCatalogueRepository _repository({bool price = true}) =>
    FakeCatalogueRepository()
      ..catalogue = Success([
        catalogueCourseFromJson({
          ...coursePayload,
          if (!price) 'price': null,
        }),
      ])
      ..page = Success(
        coursePageFromJson({
          ...pagePayload,
          if (!price) 'price': null,
        }),
      );

void main() {
  group('ACC-02: access app hides purchase and activation', () {
    const signedIn = AuthSignedIn(
      AppUser(id: 'u1', email: 'student@example.com'),
    );
    for (final state in <AuthState>[const AuthSignedOut(), signedIn]) {
      testWidgets('course page has no buy, price or activation for $state', (
        tester,
      ) async {
        await _pump(
          tester,
          _repository(),
          page: true,
          purchase: true,
          accessApp: true,
          state: state,
        );
        expect(find.text('Buy'), findsNothing);
        expect(find.text('Have an activation code?'), findsNothing);
        expect(find.text('Sign in or enter an activation code.'), findsNothing);
        expect(find.textContaining('EGP'), findsNothing);
        expect(find.textContaining('240'), findsNothing);
      });
    }
    testWidgets('ACC-02: signed out is offered sign-in for the free topic', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _repository(),
        page: true,
        accessApp: true,
      );
      // Beside the Free tag, and at the end of the page.
      expect(find.text('Sign in to try the free topic'), findsNWidgets(2));
      await tester.ensureVisible(
        find.text('Sign in to try the free topic').last,
      );
      await tester.tap(find.text('Sign in to try the free topic').last);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/sign-in');
    });
    testWidgets('ACC-02: no free-topic sign-in link on the web', (
      tester,
    ) async {
      await _pump(tester, _repository(), page: true);
      expect(find.text('Sign in to try the free topic'), findsNothing);
    });
    testWidgets('ACC-02: the list is not called yours', (tester) async {
      await _pump(tester, _repository(), accessApp: true);
      expect(find.text('Courses'), findsOneWidget);
      expect(find.text('Your courses'), findsNothing);
    });
    testWidgets('catalogue card has no price', (tester) async {
      await _pump(tester, _repository(), purchase: true, accessApp: true);
      expect(find.textContaining('EGP'), findsNothing);
      expect(find.text('Buy'), findsNothing);
    });
  });

  group('PAY-02: course page purchase CTA', () {
    const signedIn = AuthSignedIn(
      AppUser(id: 'u1', email: 'student@example.com'),
    );
    const order = Order(
      id: 'o1',
      courseId: 'c1',
      status: OrderStatus.awaitingPayment,
      amountMinor: 240000,
      currency: 'EGP',
    );
    final cases = <(String, PurchaseStatus, String, String)>[
      ('none', const PurchaseNone(), 'Buy', '/catalogue/sat-math/buy'),
      (
        'awaiting payment',
        const PurchaseAwaitingPayment(order),
        'Continue payment',
        '/catalogue/sat-math/buy',
      ),
      (
        'under review',
        const PurchaseUnderReview(order),
        'View request',
        '/catalogue/sat-math/buy',
      ),
      (
        'rejected',
        const PurchaseRejected(order),
        'View request',
        '/catalogue/sat-math/buy',
      ),
      (
        'enrolled',
        const PurchaseEnrolled(),
        'Go to course',
        'preview:sat-math',
      ),
    ];
    for (final (name, status, label, destination) in cases) {
      testWidgets('$name shows "$label" and navigates', (tester) async {
        await _pump(
          tester,
          _repository(),
          page: true,
          purchase: true,
          state: signedIn,
          purchaseStatus: FakePurchaseStatus()..result = Success(status),
        );
        final button = find.text(label);
        await tester.ensureVisible(button);
        expect(button, findsOneWidget);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(
          find.text(
            destination.startsWith('preview')
                ? destination
                : 'destination:$destination',
          ),
          findsOneWidget,
        );
      });
    }
    testWidgets('signed out Buy goes to sign-up', (tester) async {
      await _pump(tester, _repository(), page: true, purchase: true);
      await tester.tap(find.text('Buy'));
      await tester.pumpAndSettle();
      expect(find.text('destination:/sign-up'), findsOneWidget);
    });
    testWidgets('PAY-02: signed out Buy carries the checkout path in from', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _repository(),
        page: true,
        purchase: true,
      );
      await tester.tap(find.text('Buy'));
      await tester.pumpAndSettle();
      final uri = router.routeInformationProvider.value.uri;
      expect(uri.path, '/sign-up');
      expect(uri.queryParameters, {'from': '/catalogue/sat-math/buy'});
    });
    testWidgets('a failed status lookup still shows Buy', (tester) async {
      await _pump(
        tester,
        _repository(),
        page: true,
        purchase: true,
        state: signedIn,
        purchaseStatus: FakePurchaseStatus()
          ..result = const Failure(AppError('network')),
      );
      expect(find.text('Buy'), findsOneWidget);
    });
    testWidgets('no Buy without a price', (tester) async {
      await _pump(
        tester,
        _repository(price: false),
        page: true,
        purchase: true,
        state: signedIn,
      );
      expect(find.text('Buy'), findsNothing);
    });
    testWidgets('purchase disabled hides every purchase button', (
      tester,
    ) async {
      await _pump(tester, _repository(), page: true, state: signedIn);
      for (final label in ['Buy', 'Continue payment', 'View request']) {
        expect(find.text(label), findsNothing);
      }
    });
  });
  testWidgets(
    'CRS-06: course page shows Try the free topic only when signed in, '
    'not enrolled and a free topic exists',
    (tester) async {
      const signedIn = AuthSignedIn(
        AppUser(id: 'u1', email: 'student@example.com'),
      );
      final maps = FakePreviewMapRepository();
      await _pump(
        tester,
        _repository(),
        page: true,
        state: signedIn,
        maps: maps,
      );
      final action = find.text('Try the free topic');
      await tester.ensureVisible(action);
      expect(action, findsOneWidget);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('preview:sat-math'), findsOneWidget);
      expect(maps.slugs, ['sat-math']);
    },
  );
  testWidgets('CRS-06: signed out course page keeps signup action', (
    tester,
  ) async {
    await _pump(tester, _repository(), page: true);
    expect(find.text('Try the free topic'), findsNothing);
  });
  for (final expired in [false, true]) {
    testWidgets(
      'CRS-06: enrolled course page hides free topic action '
      '(expired: $expired)',
      (tester) async {
        final maps = FakePreviewMapRepository()
          ..result = expired
              ? const Failure(AppError('access_expired'))
              : const Success(
                  CourseMap(
                    courseId: 'c1',
                    slug: 'sat-math',
                    title: 'SAT Math',
                    continueTopic: null,
                    units: [],
                  ),
                );
        await _pump(
          tester,
          _repository(),
          page: true,
          state: const AuthSignedIn(
            AppUser(id: 'u1', email: 'student@example.com'),
          ),
          maps: maps,
        );
        expect(find.text('Try the free topic'), findsNothing);
      },
    );
  }
  testWidgets('CRS-06: course page without free topic hides preview action', (
    tester,
  ) async {
    final repo = _repository()
      ..page = Success(
        coursePageFromJson({...pagePayload, 'units': <Object?>[]}),
      );
    final maps = FakePreviewMapRepository();
    await _pump(
      tester,
      repo,
      page: true,
      state: const AuthSignedIn(
        AppUser(id: 'u1', email: 'student@example.com'),
      ),
      maps: maps,
    );
    expect(find.text('Try the free topic'), findsNothing);
    expect(maps.slugs, isEmpty);
  });

  testWidgets('catalogue_shows_welcome_illustration_and_hue_bands', (
    tester,
  ) async {
    await _pump(tester, _repository());
    expect(
      tester.widget<AppIllustration>(find.byType(AppIllustration)).name,
      AppIllustrationName.welcome,
    );
    expect(tester.widget<IconTile>(find.byType(IconTile)).hue, SubjectHue.blue);
    expect(find.byKey(const ValueKey('course-hue-0')), findsOneWidget);
    expect(find.text('Your courses'), findsOneWidget);
    // The H1 is the only title; the app bar stays untitled.
    expect(find.text('Courses'), findsNothing);
  });
  testWidgets('empty_catalogue_shows_illustration', (tester) async {
    await _pump(tester, FakeCatalogueRepository());
    expect(
      tester.widget<AppIllustration>(find.byType(AppIllustration)).name,
      AppIllustrationName.emptyCourses,
    );
  });

  for (final page in [false, true]) {
    testWidgets('PAY-01: $page loading shows skeleton', (tester) async {
      await _pump(tester, _repository(), page: page, load: false);
      expect(find.byType(AppSkeleton), findsOneWidget);
    });
    for (final code in ['network', 'internal']) {
      testWidgets('PAY-01: $page $code is safe and retry reloads', (
        tester,
      ) async {
        final repo = _repository()
          ..catalogue = Failure(AppError(code, 'private details'))
          ..page = Failure(AppError(code, 'private details'));
        await _pump(tester, repo, page: page);
        expect(find.textContaining('private details'), findsNothing);
        expect(
          find.text(
            code == 'network'
                ? 'Check your connection and try again.'
                : 'Something went wrong. Try again.',
          ),
          findsOneWidget,
        );
        repo
          ..catalogue = _repository().catalogue
          ..page = _repository().page;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('SAT Math'), findsOneWidget);
        expect(page ? repo.slugs.length : repo.catalogueCalls, 2);
      });
    }
    for (final width in [360.0, 1280.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('PAY-01: $page fits $width at $scale text', (tester) async {
          await _pump(
            tester,
            _repository(),
            page: page,
            width: width,
            scale: scale,
            purchase: true,
          );
          expect(find.text('SAT Math'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
    for (final purchase in [false, true]) {
      testWidgets('PAY-01: $page price gated by $purchase', (tester) async {
        await _pump(tester, _repository(), page: page, purchase: purchase);
        final price = find.text('EGP 2,400');
        if (purchase) await tester.ensureVisible(price);
        expect(price, purchase ? findsOneWidget : findsNothing);
        expect(
          find.textContaining('Buy'),
          page && purchase ? findsOneWidget : findsNothing,
        );
        if (page && !purchase) {
          expect(
            find.text('Sign in or enter an activation code.'),
            findsOneWidget,
          );
        }
      });
    }
    testWidgets('PAY-01: $page null price hides price row', (tester) async {
      await _pump(
        tester,
        _repository(price: false),
        page: page,
        purchase: true,
      );
      expect(find.textContaining('EGP'), findsNothing);
      expect(find.textContaining('USD'), findsNothing);
    });
    testWidgets('PAY-01: $page English content renders LTR', (
      tester,
    ) async {
      const title = 'Algebra';
      final repo = _repository()
        ..catalogue = Success([
          catalogueCourseFromJson({
            ...coursePayload,
            'title': title,
            'description': title,
          }),
        ])
        ..page = Success(
          coursePageFromJson({
            ...pagePayload,
            'title': title,
            'description': title,
          }),
        );
      await _pump(tester, repo, page: page);
      for (final text in tester.widgetList<Text>(find.text(title))) {
        expect(text.textDirection, TextDirection.ltr);
      }
    });
  }
  testWidgets('PAY-01: catalogue empty state is explicit', (tester) async {
    await _pump(tester, FakeCatalogueRepository());
    expect(find.text('No courses yet'), findsOneWidget);
    expect(
      find.text("Courses will appear here once they're published."),
      findsOneWidget,
    );
  });
  testWidgets('PAY-01: catalogue card opens the syllabus slug', (tester) async {
    final router = await _pump(tester, _repository());
    expect(find.text('3 topics'), findsOneWidget);
    expect(find.text('Build your math skills.'), findsOneWidget);
    await tester.tap(find.text('See the syllabus'));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/catalogue/sat-math',
    );
  });
  testWidgets('PAY-01: syllabus numbers reset per unit with free badge', (
    tester,
  ) async {
    await _pump(tester, _repository(), page: true);
    for (final text in [
      'Algebra',
      'Advanced math',
      'Linear equations',
      'Systems',
      'Quadratics',
      '1.1',
      '1.2',
      '2.1',
      '4 subtopics',
      'Free',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.text('Try free'), findsNothing);
  });
  testWidgets('PAY-01: page with no units keeps header and activation CTA', (
    tester,
  ) async {
    final repo = _repository()
      ..page = Success(
        coursePageFromJson({
          ...pagePayload,
          'units': <Object?>[],
        }),
      );
    await _pump(tester, repo, page: true);
    expect(find.text('SAT Math'), findsOneWidget);
    expect(find.text('Have an activation code?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final signedIn in [false, true]) {
    testWidgets('PAY-01: activation CTA targets auth state $signedIn', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _repository(),
        page: true,
        state: signedIn
            ? const AuthSignedIn(AppUser(id: 'u1', email: 'a@b.co'))
            : const AuthSignedOut(),
      );
      final cta = find.text('Have an activation code?');
      await tester.ensureVisible(cta);
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        signedIn ? '/activate' : '/sign-up',
      );
    });
  }
  testWidgets('PAY-01: invalid_input shows course not found and browse', (
    tester,
  ) async {
    final repo = _repository()
      ..page = const Failure(AppError('invalid_input', 'private details'));
    final router = await _pump(tester, repo, page: true);
    expect(find.text('Course not found'), findsOneWidget);
    expect(find.text("This course isn't available."), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    await tester.tap(find.text('Browse courses'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/catalogue');
  });
}
