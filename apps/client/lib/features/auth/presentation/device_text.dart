import 'package:sat_east_client/core/presentation/format_date.dart';
import 'package:sat_east_client/features/auth/domain/entities/device.dart';

/// 'Windows' / 'Android' / 'Website' instead of the stored platform value.
String? platformName(String? platform) => switch (platform) {
  'windows' => 'Windows',
  'android' => 'Android',
  'ios' => 'iOS',
  'web' => 'Website',
  _ => platform,
};

String deviceName(Device device) =>
    device.label ?? platformName(device.platform) ?? 'Unknown device';

/// Tells apart devices with the same name, e.g. two 'Windows app's.
String deviceCode(Device device) {
  final id = device.id.replaceAll('-', '').toUpperCase();
  return 'Code ${id.length > 6 ? id.substring(0, 6) : id}';
}

/// Null when the server did not send the date.
String? deviceFirstUsed(Device device) => switch (device.createdAt) {
  final created? => 'First used ${formatLongDate(created)}',
  null => null,
};

/// The device allowance is a rolling window, not a calendar month.
const changesComeBack = 'Changes come back 30 days after you use them.';

String changesLeftText(int left) => left == 0
    ? 'No changes left'
    : '$left ${left == 1 ? 'change' : 'changes'} left';
