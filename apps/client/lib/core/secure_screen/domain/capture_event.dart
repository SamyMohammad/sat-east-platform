import 'package:equatable/equatable.dart';

/// What the device reported. Wire names match `log_capture_event` (docs/07).
enum CaptureKind {
  screenshot('screenshot'),
  recording('recording'),
  printscreen('printscreen');

  const CaptureKind(this.wire);

  final String wire;
}

enum CapturePlatform {
  android('android'),
  ios('ios'),
  web('web');

  const CapturePlatform(this.wire);

  final String wire;
}

/// A capture attempt detected on the device. Window focus loss is not one.
final class CaptureEvent extends Equatable {
  const CaptureEvent(this.kind);

  final CaptureKind kind;

  @override
  List<Object?> get props => [kind];
}
