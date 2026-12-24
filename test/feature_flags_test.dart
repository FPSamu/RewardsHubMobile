import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rewardshub_mobile/core/flags/feature_flags.dart';
import 'package:rewardshub_mobile/core/network/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend implements HttpClientAdapter {
  _Backend(this.answer);

  /// Returns (status, body) or throws.
  final FutureOr<(int, Object?)> Function(RequestOptions) answer;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? data,
      Future<void>? cancel) async {
    requests.add(options);
    final (status, body) = await answer(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const flag = FeatureFlag.notificationCenter;

  _Backend serve(FutureOr<(int, Object?)> Function(RequestOptions) answer) {
    final backend = _Backend(answer);
    ApiClient.instance.httpClientAdapter = backend;
    return backend;
  }

  (int, Object?) flags(bool value) => (200, {
        'flags': {flag.key: value}
      });

  Future<void> savedAs(Object? value) async {
    SharedPreferences.setMockInitialValues(
        value == null ? {} : {'feature_flags': value});
    await FeatureFlags.load();
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({'token': 'abc'});
    PackageInfo.setMockInitialValues(
      appName: 'RewardsHub',
      packageName: 'com.rewardshub.mobile',
      version: '1.2.3',
      buildNumber: '6',
      buildSignature: '',
    );
    ApiClient.init();
    await savedAs(null);
  });

  test('uses the default in code until the server answers', () {
    expect(FeatureFlags.isEnabled(flag), flag.defaultValue);
  });

  test('identifies the app, platform, version and account', () async {
    final backend = serve((_) => flags(true));
    await FeatureFlags.refresh();

    final sent = backend.requests.single;
    expect(sent.path, '/flags');
    expect(sent.queryParameters,
        {'app': 'client_app', 'platform': 'android', 'version': '1.2.3'});
    expect(sent.headers['Authorization'], 'Bearer abc');
  });

  test('applies the answer and remembers it for the next launch', () async {
    serve((_) => flags(true));
    await FeatureFlags.refresh();
    expect(FeatureFlags.isEnabled(flag), isTrue);

    await FeatureFlags.load();
    expect(FeatureFlags.isEnabled(flag), isTrue);
  });

  test('ignores damaged saved values', () async {
    await savedAs('{no es json');
    expect(FeatureFlags.isEnabled(flag), flag.defaultValue);
    await savedAs('{"notification_center":"true"}');
    expect(FeatureFlags.isEnabled(flag), flag.defaultValue);
  });

  group('keeps the last values', () {
    setUp(() => savedAs('{"notification_center":true}'));

    test('with no connection', () async {
      serve((o) => throw DioException.connectionError(
          requestOptions: o, reason: 'offline'));
      await FeatureFlags.refresh();
      expect(FeatureFlags.isEnabled(flag), isTrue);
    });

    for (final status in [404, 429, 500]) {
      test('on a $status', () async {
        serve((_) => (status, {'message': 'x'}));
        await FeatureFlags.refresh();
        expect(FeatureFlags.isEnabled(flag), isTrue);
      });
    }

    test('on an answer it does not understand', () async {
      serve((_) => (200, {'otra': 'cosa'}));
      await FeatureFlags.refresh();
      expect(FeatureFlags.isEnabled(flag), isTrue);
    });

    test('while the server is still waking up', () async {
      final wake = Completer<void>();
      serve((_) async {
        await wake.future;
        return flags(false);
      });
      final pending = FeatureFlags.refresh();
      expect(FeatureFlags.isEnabled(flag), isTrue);
      wake.complete();
      await pending;
      expect(FeatureFlags.isEnabled(flag), isFalse);
    });
  });

  test('clear forgets the values in memory and on the device', () async {
    await savedAs('{"notification_center":true}');
    await FeatureFlags.clear();
    expect(FeatureFlags.isEnabled(flag), flag.defaultValue);
    await FeatureFlags.load();
    expect(FeatureFlags.isEnabled(flag), flag.defaultValue);
  });

  test('a slow answer from before signing in does not win', () async {
    final slow = Completer<void>();
    var calls = 0;
    serve((_) async {
      if (calls++ > 0) return flags(true);
      await slow.future;
      return flags(false);
    });
    final beforeSignIn = FeatureFlags.refresh();
    await pumpEventQueue();
    await FeatureFlags.refresh();
    slow.complete();
    await beforeSignIn;

    expect(calls, 2);
    expect(FeatureFlags.isEnabled(flag), isTrue);
  });

  test('an answer for the previous account is dropped after logout', () async {
    final answer = Completer<void>();
    serve((_) async {
      await answer.future;
      return flags(true);
    });
    final pending = FeatureFlags.refresh();
    await FeatureFlags.clear();
    answer.complete();
    await pending;

    expect(FeatureFlags.isEnabled(flag), flag.defaultValue);
    await FeatureFlags.load();
    expect(FeatureFlags.isEnabled(flag), flag.defaultValue);
  });
}
