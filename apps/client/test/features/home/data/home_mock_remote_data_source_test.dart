import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/home/data/datasources/home_mock_remote_data_source.dart';
import 'package:sat_east_client/features/home/data/repositories/home_mock_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

HomeMockRemoteDataSource _source(Object? payload) =>
    HomeMockRemoteDataSource((_, _) async => payload);

HomeMockRemoteDataSource _throwing(Exception error) =>
    HomeMockRemoteDataSource((_, _) async => throw error);

void main() {
  test('MCK-01: calls get_mock_hub and returns the running group', () async {
    final calls = <(String, Map<String, Object?>)>[];
    final source = HomeMockRemoteDataSource((fn, params) async {
      calls.add((fn, params));
      return <String, dynamic>{'active_group': 'group-id', 'forms': <Object>[]};
    });
    final result = await source.activeGroup('sat-id');
    expect((result as Success<String?>).value, 'group-id');
    expect(calls, hasLength(1));
    expect(calls.single.$1, 'get_mock_hub');
    expect(calls.single.$2, {'p_course_id': 'sat-id'});
  });
  test('MCK-01: a null active_group means nothing is running', () async {
    final result = await _source({'active_group': null}).activeGroup('sat-id');
    expect((result as Success<String?>).value, isNull);
  });
  test('MCK-01: a malformed payload is a Failure', () async {
    for (final payload in <Object?>[
      null,
      'group-id',
      <Object>[],
      <String, Object?>{},
      {'active_group': ''},
      {'active_group': '  '},
      {'active_group': 7},
      {'active_group': true},
    ]) {
      final result = await _source(payload).activeGroup('sat-id');
      expect(
        (result as Failure<String?>).error.code,
        ErrorCodes.internal,
        reason: '$payload',
      );
    }
  });
  test('MCK-01: PostgrestException maps to AppError', () async {
    final result = await _throwing(
      const PostgrestException(message: ErrorCodes.forbidden),
    ).activeGroup('sat-id');
    expect((result as Failure<String?>).error.code, ErrorCodes.forbidden);
  });
  test('MCK-01: a transport exception maps to network', () async {
    final result = await _throwing(
      const SocketException('offline'),
    ).activeGroup('sat-id');
    expect((result as Failure<String?>).error.code, ErrorCodes.network);
  });
  test('MCK-01: the repository passes the result through', () async {
    final repository = HomeMockRepositoryImpl(
      _source({'active_group': 'group-id'}),
    );
    final result = await repository.activeGroup('sat-id');
    expect((result as Success<String?>).value, 'group-id');
  });
}
