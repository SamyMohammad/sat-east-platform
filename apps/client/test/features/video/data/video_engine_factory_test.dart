import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/video/data/services/video_engine_factory.dart';
// The analyzer resolves the stub branch of the export; the VM does not.
// ignore: unnecessary_import
import 'package:sat_east_client/features/video/data/services/video_engine_stub.dart'
    show VideoEngineStub;

void main() {
  for (final provider in VideoProvider.values) {
    test(
      'LRN-02: the VM (neither Android nor iOS) gets the stub for $provider',
      () {
        expect(createVideoEngine(provider), isA<VideoEngineStub>());
      },
    );
  }
}
