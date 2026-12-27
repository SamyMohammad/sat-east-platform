import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/supabase/edge_caller.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/features/video/data/datasources/video_remote_data_source.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/entities/video_settings.dart';
import 'package:sat_east_client/features/video/domain/entities/watched_span.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  VideoRemoteDataSource source({
    EdgeCaller? edge,
    RpcCaller? rpc,
    VideoSettingsReader? settings,
  }) => VideoRemoteDataSource(
    edge: edge ?? (_, _) async => null,
    rpc: rpc ?? (_, _) async => null,
    readSettings:
        settings ??
        () async => [
          {'key': 'video_progress_interval_s', 'value': 15},
          {'key': 'video_watermark_move_s', 'value': 7},
        ],
  );

  test('SEC-01: requests R2 playback and parses epoch expiration', () async {
    final remote = source(
      edge: (path, body) async {
        expect(path, 'video-otp');
        expect(body, {'asset_id': 'v'});
        return {
          'provider': 'r2_hls',
          'hls_url': 'https://example.test/master.m3u8',
          'expires_at': 1800000000,
          'watermark': {'name': 'Sara Ali', 'short_id': '3FA2C1'},
          'resume_s': 120,
          'session_id': '11111111-1111-4111-8111-111111111111',
        };
      },
    );
    final playback =
        (await remote.requestPlayback('v') as Success<VideoPlayback>).value
            as HlsPlayback;
    expect(playback.hlsUrl, 'https://example.test/master.m3u8');
    expect(
      playback.expiresAt,
      DateTime.fromMillisecondsSinceEpoch(1800000000000, isUtc: true),
    );
    expect(playback.watermarkText, 'Sara Ali \u00b7 3FA2C1');
    expect(playback.resumeS, 120);
    expect(playback.sessionId, '11111111-1111-4111-8111-111111111111');
  });
  test(
    'SEC-11: a renewal sends the session id, a takeover sends none',
    () async {
      final bodies = <Map<String, Object?>>[];
      final remote = source(
        edge: (_, body) async {
          bodies.add(body);
          return {
            'provider': 'r2_hls',
            'hls_url': 'https://example.test/master.m3u8',
            'expires_at': 1800000000,
            'watermark': {'name': null, 'short_id': '3FA2C1'},
            'resume_s': 0,
            'session_id': '11111111-1111-4111-8111-111111111111',
          };
        },
      );
      await remote.requestPlayback('v');
      await remote.requestPlayback(
        'v',
        sessionId: '11111111-1111-4111-8111-111111111111',
      );
      expect(bodies, [
        {'asset_id': 'v'},
        {'asset_id': 'v', 'session_id': '11111111-1111-4111-8111-111111111111'},
      ]);
    },
  );
  test('SEC-11: a null session id (staff) is accepted', () async {
    final result = await source(
      edge: (_, _) async => {
        'provider': 'r2_hls',
        'hls_url': 'https://example.test/master.m3u8',
        'expires_at': 1800000000,
        'watermark': {'name': null, 'short_id': '3FA2C1'},
        'resume_s': 0,
        'session_id': null,
      },
    ).requestPlayback('v');
    expect((result as Success<VideoPlayback>).value.sessionId, isNull);
  });
  for (final session in <Map<String, Object?>>[
    // Missing must not read as null: a renewal would take the stream over.
    <String, Object?>{},
    {'session_id': ''},
    {'session_id': 'not-a-uuid'},
    {'session_id': 7},
  ]) {
    test('SEC-11: a malformed session fails internally $session', () async {
      final result = await source(
        edge: (_, _) async => {
          'provider': 'r2_hls',
          'hls_url': 'https://example.test/master.m3u8',
          'expires_at': 1800000000,
          'watermark': {'name': null, 'short_id': '3FA2C1'},
          'resume_s': 0,
          ...session,
        },
      ).requestPlayback('v');
      expect((result as Failure<VideoPlayback>).error.code, 'internal');
    });
  }
  test('SEC-11: maps playback_superseded from the Edge Function', () async {
    final result = await source(
      edge: (_, _) async => throw const FunctionException(
        status: 409,
        details: {
          'error': {'code': 'playback_superseded'},
        },
      ),
    ).requestPlayback('v', sessionId: '11111111-1111-4111-8111-111111111111');
    expect(
      (result as Failure<VideoPlayback>).error.code,
      'playback_superseded',
    );
  });
  test(
    'SEC-01: null watermark name accepted by the server becomes empty text',
    () async {
      final result = await source(
        edge: (_, _) async => {
          'provider': 'r2_hls',
          'hls_url': 'https://example.test/master.m3u8',
          'expires_at': 1800000000,
          'watermark': {'name': null, 'short_id': '3FA2C1'},
          'resume_s': 0,
          'session_id': null,
        },
      ).requestPlayback('v');
      expect(
        ((result as Success<VideoPlayback>).value as HlsPlayback).watermarkName,
        '',
      );
    },
  );
  test('LRN-02: maps FunctionException video_needed', () async {
    final result = await source(
      edge: (_, _) async => throw const FunctionException(
        status: 400,
        details: {
          'error': {'code': 'video_needed'},
        },
      ),
    ).requestPlayback('v');
    expect((result as Failure<VideoPlayback>).error.code, 'video_needed');
  });
  test(
    'LRN-02: sends watched span and position without client percentage',
    () async {
      final remote = source(
        rpc: (fn, params) async {
          expect(fn, 'save_video_progress');
          expect(params, {
            'p_asset_id': 'v',
            'p_from_s': 0,
            'p_to_s': 14,
            'p_position_s': 14,
          });
          return {'pct': 80, 'done': true};
        },
      );
      final result = await remote.saveProgress(
        'v',
        const WatchedSpan(fromS: 0, toS: 14),
        14,
      );
      expect((result as Success<({int pct, bool done})>).value, (
        pct: 80,
        done: true,
      ));
    },
  );
  test('SEC-11: saving carries the session id and maps superseded', () async {
    Map<String, Object?>? sent;
    final remote = source(
      rpc: (_, params) async {
        sent = params;
        if (params['p_session_id'] == 'old') {
          throw const PostgrestException(message: 'playback_superseded');
        }
        return {'pct': 10, 'done': false};
      },
    );
    const span = WatchedSpan(fromS: 0, toS: 14);
    await remote.saveProgress(
      'v',
      span,
      14,
      sessionId: '11111111-1111-4111-8111-111111111111',
    );
    expect(sent?['p_session_id'], '11111111-1111-4111-8111-111111111111');
    final refused = await remote.saveProgress('v', span, 14, sessionId: 'old');
    expect(
      (refused as Failure<({int pct, bool done})>).error.code,
      'playback_superseded',
    );
  });
  test('SEC-01: maps forbidden save error', () async {
    final result = await source(
      rpc: (_, _) async => throw const PostgrestException(message: 'forbidden'),
    ).saveProgress('v', const WatchedSpan(fromS: 0, toS: 14), 14);
    expect((result as Failure<({int pct, bool done})>).error.code, 'forbidden');
  });
  test('LRN-02: reads both video settings', () async {
    final result = await source().loadSettings();
    final settings = (result as Success<VideoSettings>).value;
    expect(settings.progressIntervalS, 15);
    expect(settings.watermarkMoveS, 7);
  });
  for (final rows in <Object?>[
    [],
    [
      {'key': 'video_progress_interval_s', 'value': 15},
    ],
    [
      {'key': 'video_progress_interval_s', 'value': 0},
      {'key': 'video_watermark_move_s', 'value': 7},
    ],
    [
      {'key': 'video_progress_interval_s', 'value': '15'},
      {'key': 'video_watermark_move_s', 'value': 7},
    ],
  ]) {
    test(
      'LRN-02: missing or malformed settings fail internally $rows',
      () async {
        final result = await source(settings: () async => rows).loadSettings();
        expect((result as Failure<VideoSettings>).error.code, 'internal');
      },
    );
  }
  for (final response in <Object?>[
    null,
    {},
    {'provider': 'unknown', 'resume_s': 0},
    {'provider': 'youtube', 'resume_s': 0, 'youtube_id': 'dQw4w9WgXcQ'},
  ]) {
    test('SEC-01: malformed playback fails internally $response', () async {
      final result = await source(
        edge: (_, _) async => response,
      ).requestPlayback('v');
      expect((result as Failure<VideoPlayback>).error.code, 'internal');
    });
  }
  test('LRN-02: transport timeout maps to network', () async {
    final result = await source(
      edge: (_, _) async => throw TimeoutException('offline'),
    ).requestPlayback('v');
    expect((result as Failure<VideoPlayback>).error.code, 'network');
  });
  test('LRN-02: malformed progress fails internally', () async {
    final result = await source(
      rpc: (_, _) async => {'pct': 101, 'done': true},
    ).saveProgress('v', const WatchedSpan(fromS: 0, toS: 14), 14);
    expect((result as Failure<({int pct, bool done})>).error.code, 'internal');
  });
  testWidgets('LRN-02: a save that never answers times out as network', (
    tester,
  ) async {
    final hung = Completer<Object?>();
    Result<({int pct, bool done})>? result;
    unawaited(
      source(rpc: (_, _) => hung.future)
          .saveProgress('v', const WatchedSpan(fromS: 0, toS: 14), 14)
          .then((value) => result = value),
    );

    await tester.pump(const Duration(seconds: 10));

    expect((result! as Failure<({int pct, bool done})>).error.code, 'network');
  });
}
