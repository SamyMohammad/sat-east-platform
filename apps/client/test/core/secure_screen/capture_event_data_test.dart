import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/secure_screen/data/capture_event_remote_data_source.dart';
import 'package:sat_east_client/core/secure_screen/data/capture_event_repository_impl.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fakes/fake_rpc.dart';

void main() {
  late FakeRpc rpc;
  late CaptureEventRepositoryImpl repository;

  setUp(() {
    rpc = FakeRpc();
    repository = CaptureEventRepositoryImpl(
      CaptureEventRemoteDataSource(rpc.call, CapturePlatform.ios),
    );
  });

  test('SEC-06: log sends kind, platform and route', () async {
    final result = await repository.log(
      const CaptureEvent(CaptureKind.screenshot),
      route: '/topics/t1',
    );

    expect(result, isA<Success<void>>());
    expect(rpc.calls.single.$1, 'log_capture_event');
    expect(rpc.calls.single.$2, {
      'p_kind': 'screenshot',
      'p_platform': 'ios',
      'p_route': '/topics/t1',
    });
  });

  for (final kind in CaptureKind.values) {
    test('SEC-06: wire name for ${kind.name}', () async {
      await repository.log(CaptureEvent(kind), route: '/');

      expect(rpc.calls.single.$2['p_kind'], kind.name);
    });
  }

  test('SEC-06: a long route is truncated to 200 characters', () async {
    await repository.log(
      const CaptureEvent(CaptureKind.screenshot),
      route: '/${'a' * 300}',
    );

    expect((rpc.calls.single.$2['p_route']! as String).length, 200);
  });

  test('SEC-06: teacher no-op response is a success', () async {
    rpc.response = {'ok': true, 'logged': false};

    final result = await repository.log(
      const CaptureEvent(CaptureKind.screenshot),
      route: '/',
    );

    expect(result, isA<Success<void>>());
  });

  test('SEC-06: rate_limited maps through the shared mapper', () async {
    rpc.error = const PostgrestException(message: ErrorCodes.rateLimited);

    final result = await repository.log(
      const CaptureEvent(CaptureKind.recording),
      route: '/',
    );

    expect((result as Failure<void>).error.code, ErrorCodes.rateLimited);
  });

  test('SEC-06: unknown server message becomes internal', () async {
    rpc.error = const PostgrestException(message: 'db details');

    final result = await repository.log(
      const CaptureEvent(CaptureKind.recording),
      route: '/',
    );

    expect((result as Failure<void>).error.code, ErrorCodes.internal);
  });

  for (final error in [
    const SocketException('offline'),
    TimeoutException('timeout'),
  ]) {
    test('SEC-06: transport $error becomes network', () async {
      rpc.error = error;

      final result = await repository.log(
        const CaptureEvent(CaptureKind.printscreen),
        route: '/',
      );

      expect((result as Failure<void>).error.code, ErrorCodes.network);
    });
  }
}
