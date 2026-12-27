import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/domain/entities/device.dart';
import 'package:sat_east_client/features/auth/presentation/auth_copy.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/device_text.dart';
import 'package:sat_east_client/features/auth/presentation/last_used.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_card.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/app_overlays.dart';
import 'package:sat_east_client/shared/widgets/contact_teacher_button.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Device-limit gate (S-11): choose a device to remove, or sign out.
class DeviceGateScreen extends StatefulWidget {
  const DeviceGateScreen({super.key, this.now, this.accessApp});

  /// Access app: offers the teacher's contact when no change is left (null
  /// follows [Env.isAccessApp]).
  final bool? accessApp;

  /// Injected clock for the relative "Last used" text.
  final DateTime Function()? now;

  @override
  State<DeviceGateScreen> createState() => _DeviceGateScreenState();
}

class _DeviceGateScreenState extends State<DeviceGateScreen> {
  String? _selectedId;

  Future<void> _confirmRemove(Device device) async {
    final cubit = context.read<AuthCubit>();
    final name = deviceName(device);
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: 'Remove $name?',
        content: Text('It will be signed out there.\n${deviceCode(device)}'),
        actions: [
          LoadingButton(
            label: 'Cancel',
            variant: AppButtonVariant.tertiary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          LoadingButton(
            label: 'Remove',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await cubit.removeDevice(device.id);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<AuthCubit, AuthState>(
    buildWhen: (_, next) => next is AuthDeviceGate,
    builder: (context, state) {
      if (state is! AuthDeviceGate) {
        return AuthCard(
          illustration: AppIllustrationName.deviceLimit,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: LoadingButton(
                label: 'Sign out',
                variant: AppButtonVariant.tertiary,
                onPressed: context.read<AuthCubit>().signOut,
              ),
            ),
          ],
        );
      }
      return _gate(context, state);
    },
  );

  Widget _gate(BuildContext context, AuthDeviceGate gate) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final n = gate.devices.length;
    final exhausted = gate.changesLeft == 0;
    final selected = gate.devices.where((d) => d.id == _selectedId).firstOrNull;
    final now = (widget.now ?? DateTime.now)();
    return AuthCard(
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s3,
        children: [
          LoadingButton(
            label: selected == null
                ? 'Remove and continue'
                : 'Remove ${deviceName(selected)} and continue',
            isLoading: gate.removing,
            expanded: true,
            onPressed: exhausted || selected == null
                ? null
                : () => _confirmRemove(selected),
          ),
          LoadingButton(
            label: 'Sign out instead',
            variant: AppButtonVariant.secondary,
            expanded: true,
            onPressed: gate.removing ? null : context.read<AuthCubit>().signOut,
          ),
        ],
      ),
      children: [
        Text(
          exhausted
              ? '${changesLeftText(0)}.'
              : "You're already using $n devices",
          style: theme.textTheme.headlineSmall,
        ),
        if (gate.error case final error?)
          AppBanner(
            message: authErrorCopy(error.code),
            kind: AppBannerKind.error,
          ),
        RadioGroup<String>(
          groupValue: _selectedId,
          onChanged: (id) {
            if (!gate.removing) setState(() => _selectedId = id);
          },
          child: Column(
            children: [
              for (final device in gate.devices)
                RadioListTile<String>(
                  value: device.id,
                  enabled: !gate.removing,
                  contentPadding: EdgeInsets.zero,
                  title: Text(deviceName(device)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (device.lastSeenAt case final seen?)
                        Text(lastUsedText(seen, now)),
                      if (deviceFirstUsed(device) case final first?)
                        Text(first),
                      Text(deviceCode(device)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Text(
          exhausted
              ? '$changesComeBack Keep using one of your current devices, '
                    'or contact your teacher.'
              : 'You can use $n devices. '
                    'To continue on this device, remove one of them.',
          style: muted,
        ),
        if (exhausted &&
            (widget.accessApp ?? Env.isAccessApp) &&
            ContactTeacherButton.isAvailable)
          const ContactTeacherButton(),
        if (!exhausted)
          Text(
            'Removing a device signs it out and uses 1 change. '
            'You have ${changesLeftText(gate.changesLeft)}. $changesComeBack',
            style: muted,
          ),
        const AppIllustration(AppIllustrationName.deviceLimit),
      ],
    );
  }
}
