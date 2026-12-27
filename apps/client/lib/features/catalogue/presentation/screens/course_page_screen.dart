import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/course_page.dart';
import 'package:sat_east_client/features/catalogue/presentation/catalogue_copy.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/course_page_cubit.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/course_page_state.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/catalogue/presentation/widgets/catalogue_frame.dart';
import 'package:sat_east_client/features/catalogue/presentation/widgets/syllabus_unit.dart';
import 'package:sat_east_client/features/payments/domain/entities/purchase_status.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

class CoursePageScreen extends StatelessWidget {
  const CoursePageScreen({
    required this.slug,
    super.key,
    this.enablePurchase = Env.enablePurchase,
    this.accessApp,
  });

  final String slug;
  final bool enablePurchase;

  /// Access app: no buy, price or activation (null follows
  /// [Env.isAccessApp]).
  final bool? accessApp;

  @override
  Widget build(BuildContext context) {
    final signedIn = context.select<AuthCubit, bool>(
      (cubit) => cubit.state is AuthSignedIn,
    );
    final isAccessApp = accessApp ?? Env.isAccessApp;
    return BlocProvider(
      key: ValueKey((slug, signedIn)),
      create: (_) {
        final cubit = getIt<CoursePageCubit>();
        unawaited(
          cubit.load(
            slug,
            signedIn: signedIn,
            purchaseEnabled: enablePurchase && !isAccessApp,
          ),
        );
        return cubit;
      },
      child: CoursePageView(
        enablePurchase: enablePurchase,
        accessApp: isAccessApp,
      ),
    );
  }
}

class CoursePageView extends StatelessWidget {
  const CoursePageView({
    super.key,
    this.enablePurchase = Env.enablePurchase,
    this.accessApp,
  });

  final bool enablePurchase;
  final bool? accessApp;

  @override
  Widget build(BuildContext context) {
    final isAccessApp = accessApp ?? Env.isAccessApp;
    return CatalogueFrame(
      fallbackLocation: AppRoutes.catalogue,
      child: BlocBuilder<CoursePageCubit, CoursePageState>(
        builder: (context, state) => switch (state) {
          CoursePageLoading() => const Padding(
            padding: EdgeInsets.all(AppSpace.s6),
            child: AppSkeleton(),
          ),
          CoursePageFailed(:final error)
              when error.code == ErrorCodes.invalidInput =>
            EmptyState(
              title: CatalogueCopy.notFoundTitle,
              message: CatalogueCopy.notFoundBody,
              actionLabel: CatalogueCopy.browse,
              onAction: () => context.go(AppRoutes.catalogue),
            ),
          CoursePageFailed(:final error) => ErrorRetry(
            title: CatalogueCopy.errorTitle,
            message: CatalogueCopy.errorBody(error.code),
            onRetry: () => unawaited(context.read<CoursePageCubit>().retry()),
          ),
          CoursePageLoaded(:final data, :final canPreview, :final purchase) =>
            _CourseContent(
              canPreview: canPreview,
              purchase: purchase,
              page: data,
              enablePurchase: enablePurchase && !isAccessApp,
              accessApp: isAccessApp,
            ),
        },
      ),
    );
  }
}

class _CourseContent extends StatelessWidget {
  const _CourseContent({
    required this.page,
    required this.enablePurchase,
    required this.canPreview,
    required this.purchase,
    required this.accessApp,
  });

  final bool accessApp;
  final CoursePage page;
  final bool canPreview;
  final PurchaseStatus? purchase;
  final bool enablePurchase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final signedOut = context.select<AuthCubit, bool>(
      (cubit) => cubit.state is AuthSignedOut,
    );
    final signInForFree = accessApp && signedOut && page.hasFreeTopic
        ? () => context.go(AppRoutes.signIn)
        : null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s5,
        children: [
          Text(
            page.title,
            style: theme.textTheme.headlineLarge,
            textDirection: TextDirection.ltr,
          ),
          if (page.description case final description?)
            Text(
              description,
              style: theme.textTheme.bodyLarge,
              textDirection: TextDirection.ltr,
            ),
          const Divider(),
          Text(CatalogueCopy.contents, style: theme.textTheme.headlineSmall),
          for (final (index, unit) in page.units.indexed)
            SyllabusUnit(
              unit: unit,
              number: index + 1,
              onSignInForFree: signInForFree,
            ),
          const Divider(),
          if (page.price case final price? when enablePurchase)
            Text(formatPrice(price), style: theme.textTheme.titleLarge),
          if (!enablePurchase && !accessApp) const Text(CatalogueCopy.appNote),
          if (enablePurchase) _PurchaseButton(page: page, purchase: purchase),
          if (canPreview)
            FilledButton(
              onPressed: () => context.go(
                Uri(
                  path: AppRoutes.courses,
                  queryParameters: {'course': page.slug},
                ).toString(),
              ),
              child: const Text(CatalogueCopy.tryFreeTopic),
            ),
          if (signInForFree != null)
            FilledButton(
              onPressed: signInForFree,
              child: const Text(LearningCopy.signInForFreeTopic),
            ),
          if (!accessApp) const _ActivationLink(),
        ],
      ),
    );
  }
}

/// The main purchase call to action. A missing [purchase] (signed out, or
/// the lookup failed) falls back to Buy when the course has a price.
class _PurchaseButton extends StatelessWidget {
  const _PurchaseButton({required this.page, required this.purchase});

  final CoursePage page;
  final PurchaseStatus? purchase;

  @override
  Widget build(BuildContext context) {
    final signedIn = context.select<AuthCubit, bool>(
      (cubit) => cubit.state is AuthSignedIn,
    );
    final buyPath = signedIn
        ? AppRoutes.coursePurchase(page.slug)
        : Uri(
            path: AppRoutes.signUp,
            queryParameters: {'from': AppRoutes.coursePurchase(page.slug)},
          ).toString();
    final (label, path) = switch (purchase) {
      PurchaseEnrolled() => (
        CatalogueCopy.goToCourse,
        Uri(
          path: AppRoutes.courses,
          queryParameters: {'course': page.slug},
        ).toString(),
      ),
      PurchaseAwaitingPayment() => (
        CatalogueCopy.continuePayment,
        AppRoutes.coursePurchase(page.slug),
      ),
      PurchaseUnderReview() || PurchaseRejected() => (
        CatalogueCopy.viewRequest,
        AppRoutes.coursePurchase(page.slug),
      ),
      PurchaseNone() || null => (
        page.price == null ? null : CatalogueCopy.buy,
        buyPath,
      ),
    };
    if (label == null) return const SizedBox.shrink();
    return FilledButton(
      onPressed: () => context.go(path),
      child: Text(label),
    );
  }
}

class _ActivationLink extends StatelessWidget {
  const _ActivationLink();

  @override
  Widget build(BuildContext context) {
    final signedIn = context.select<AuthCubit, bool>(
      (cubit) => cubit.state is AuthSignedIn,
    );
    return TextButton(
      onPressed: () => context.go(
        signedIn ? AppRoutes.activate : AppRoutes.signUp,
      ),
      child: const Text(CatalogueCopy.activation),
    );
  }
}
