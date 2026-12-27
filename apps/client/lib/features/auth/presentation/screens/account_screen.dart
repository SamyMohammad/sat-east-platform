import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/route_refresh_listener.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/theme_mode_cubit.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/presentation/auth_copy.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_state.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/account_courses.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/account_deletion_section.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/account_devices.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/account_password_form.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/contact_teacher_button.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) {
          final cubit = getIt<AccountCubit>();
          unawaited(cubit.load());
          return cubit;
        },
      ),
      // Lazy: only the student widgets below read it.
      BlocProvider(
        create: (_) {
          final cubit = getIt<AccountDeletionCubit>();
          unawaited(cubit.load());
          return cubit;
        },
      ),
    ],
    child: const AccountView(
      deletion: AccountDeletionView(hideScheduled: true),
      deletionNotice: AccountDeletionNotice(),
    ),
  );
}

class AccountView extends StatelessWidget {
  const AccountView({
    super.key,
    this.now,
    this.enablePurchase = Env.enablePurchase,
    this.accessApp,
    this.windowsApp,
    this.deletion,
    this.deletionNotice,
  });

  /// The "Delete account" section, shown to students only (A5).
  final Widget? deletion;

  /// The scheduled-deletion warning above everything else (students only).
  final Widget? deletionNotice;

  final DateTime Function()? now;

  /// Access app: no teacher area (null follows [Env.isAccessApp]).
  final bool? accessApp;

  /// Shows the licences row (null follows [Env.isWindowsApp]).
  final bool? windowsApp;

  /// Purchase UI is web-only (ADR-006); the orders link follows the flag
  /// and is always hidden in the access app.
  final bool enablePurchase;

  static const _wideBreakpoint = 900.0;

  @override
  Widget build(BuildContext context) => RouteRefreshListener(
    location: AppRoutes.profile,
    refreshOnReselect: true,
    onRefresh: () => unawaited(context.read<AccountCubit>().load()),
    child: SingleChildScrollView(
      primary: true,
      padding: pageGutters(context).add(const EdgeInsets.all(AppSpace.s4)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _wideBreakpoint;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: wide ? AppSize.wideColumn : AppSize.readingColumn,
              ),
              child: FocusTraversalGroup(
                policy: WidgetOrderTraversalPolicy(),
                child: BlocBuilder<AccountCubit, AccountState>(
                  builder: (context, state) => switch (state) {
                    AccountLoading() => _unavailable(
                      context,
                      const AppSkeleton(),
                    ),
                    AccountError(:final error) => _unavailable(
                      context,
                      ErrorRetry(
                        title: 'Could not load your account',
                        message: authErrorCopy(error.code),
                        onRetry: () =>
                            unawaited(context.read<AccountCubit>().load()),
                      ),
                    ),
                    AccountLoaded() => _loaded(context, state, wide),
                  },
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _unavailable(BuildContext context, Widget status) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s5,
    children: [status, const _AppearanceControl(), _signOut(context)],
  );

  Widget _loaded(BuildContext context, AccountLoaded state, bool wide) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (deletionNotice case final notice?) _studentOnly(notice),
          _sections(context, state, wide),
        ],
      );

  Widget _sections(BuildContext context, AccountLoaded state, bool wide) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s5,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = AppSpace.s5;
              final width = wide
                  ? (constraints.maxWidth - gap) / 2
                  : constraints.maxWidth;
              return Flex(
                direction: wide ? Axis.horizontal : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: gap,
                children: [
                  SizedBox(width: width, child: _details(context, state)),
                  SizedBox(width: width, child: _settings(state)),
                ],
              );
            },
          ),
          if (windowsApp ?? Env.isWindowsApp)
            ListTile(
              leading: const Icon(AppIcons.info),
              title: const Text('Open-source licences'),
              trailing: const Icon(AppIcons.next),
              onTap: () => context.go(AppRoutes.licenses),
            ),
          _signOut(context),
          if (deletion case final section?) _studentOnly(section),
        ],
      );

  Widget _details(BuildContext context, AccountLoaded state) => Semantics(
    container: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s3,
      children: [
        Text('Your details', style: Theme.of(context).textTheme.titleLarge),
        Text(state.profile.fullName, textDirection: TextDirection.ltr),
        Text(state.profile.email),
        const Text('Contact your teacher to change your name.'),
        if ((accessApp ?? Env.isAccessApp) && ContactTeacherButton.isAvailable)
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: ContactTeacherButton(),
          ),
        if (state.enrollments.isNotEmpty)
          AccountCourses(enrollments: state.enrollments),
        _accountLinks(context),
      ],
    ),
  );

  Widget _accountLinks(BuildContext context) => Column(
    children: [
      BlocSelector<AuthCubit, AuthState, bool>(
        selector: (state) =>
            !(accessApp ?? Env.isAccessApp) &&
            state is AuthSignedIn &&
            state.user.isTeacher,
        builder: (context, isTeacher) => isTeacher
            ? ListTile(
                leading: const Icon(AppIcons.teacher),
                title: const Text('Teacher area'),
                trailing: const Icon(AppIcons.next),
                onTap: () => context.go(AppRoutes.teacher),
              )
            : const SizedBox.shrink(),
      ),
      // Purchase UI never shows in the access app, even with the flag
      // on: the router drops `/orders` there (ADR-006).
      if (enablePurchase && !(accessApp ?? Env.isAccessApp))
        ListTile(
          leading: const Icon(AppIcons.courses),
          title: const Text(PaymentsCopy.ordersTitle),
          trailing: const Icon(AppIcons.next),
          onTap: () => context.go(AppRoutes.orders),
        ),
    ],
  );

  Widget _settings(AccountLoaded state) => Semantics(
    container: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s5,
      children: [
        AccountDevices(
          devices: state.devices,
          changesLeft: state.changesLeft,
          busy: state.busy,
          error: state.deviceError,
          now: (now ?? DateTime.now)(),
        ),
        const _AppearanceControl(),
        if (state.error case final error?)
          AppBanner(
            message: authErrorCopy(error.code),
            kind: AppBannerKind.error,
          ),
        const ExpansionTile(
          key: ValueKey('account-password'),
          tilePadding: EdgeInsets.zero,
          title: Text('Change password'),
          children: [AccountPasswordForm()],
        ),
      ],
    ),
  );

  Widget _signOut(BuildContext context) => LoadingButton(
    label: 'Sign out',
    expanded: true,
    variant: AppButtonVariant.secondary,
    onPressed: () => unawaited(context.read<AuthCubit>().signOut()),
  );

  static Widget _studentOnly(Widget child) =>
      BlocSelector<AuthCubit, AuthState, bool>(
        selector: (state) =>
            state is AuthSignedIn && state.user.role == UserRole.student,
        builder: (context, isStudent) =>
            isStudent ? child : const SizedBox.shrink(),
      );
}

class _AppearanceControl extends StatelessWidget {
  const _AppearanceControl();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s3,
    children: [
      Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
      BlocBuilder<ThemeModeCubit, ThemeMode>(
        bloc: getIt<ThemeModeCubit>(),
        builder: (context, mode) => SegmentedButton<ThemeMode>(
          direction: MediaQuery.textScalerOf(context).scale(14) > 20
              ? Axis.vertical
              : Axis.horizontal,
          segments: const [
            ButtonSegment(
              value: ThemeMode.system,
              icon: Icon(AppIcons.systemTheme),
              label: Text('System'),
            ),
            ButtonSegment(
              value: ThemeMode.light,
              icon: Icon(AppIcons.lightTheme),
              label: Text('Light'),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              icon: Icon(AppIcons.darkTheme),
              label: Text('Dark'),
            ),
          ],
          showSelectedIcon: false,
          selected: {mode},
          onSelectionChanged: (selection) =>
              unawaited(getIt<ThemeModeCubit>().set(selection.single)),
        ),
      ),
    ],
  );
}
