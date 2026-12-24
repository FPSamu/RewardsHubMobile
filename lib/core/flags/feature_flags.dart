import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client.dart';
import '../update/update_service.dart';

/// Features this build ships with that the server can turn on or off.
///
/// [defaultValue] applies until the server has answered at least once. Add a
/// flag for risky or gradual features only, and delete it once the feature is
/// on for everyone.
enum FeatureFlag {
  /// The bell and the notification list.
  notificationCenter('notification_center', defaultValue: false);

  const FeatureFlag(this.key, {required this.defaultValue});

  final String key;
  final bool defaultValue;
}

/// Reads flags without ever making the app wait for the network.
///
/// Values come from the last answer saved on the device. [refresh] updates them
/// in the background, and a screen picks up a change the next time it is built:
/// nothing disappears while someone is using it.
///
/// Hiding a button does not disable a feature. The server checks the same flag
/// on every endpoint the feature uses.
class FeatureFlags {
  FeatureFlags._();

  static const _storageKey = 'feature_flags';

  static Map<String, bool> _values = const {};

  /// Bumped by [refresh] and [clear], so only the latest request counts: a slow
  /// answer for the previous account, or from before signing in, is dropped.
  static int _generation = 0;

  static bool isEnabled(FeatureFlag flag) =>
      _values[flag.key] ?? flag.defaultValue;

  /// Loads the last saved values. Local only, and never throws.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      _values = raw == null ? const {} : _parse(jsonDecode(raw));
    } catch (e) {
      debugPrint('[FeatureFlags] saved values ignored: $e');
      _values = const {};
    }
  }

  /// Asks the server for this account's flags. Do not await it on a path the
  /// user is waiting on: the server can take a minute to wake up.
  ///
  /// Keeps the last values on any error, including a 404 from a server that
  /// does not have the endpoint yet.
  static Future<void> refresh() async {
    final generation = ++_generation;
    try {
      final platform = defaultTargetPlatform == TargetPlatform.android
          ? 'android'
          : 'ios';
      final res = await ApiClient.instance.get(
        '/flags',
        queryParameters: {
          'app': 'client_app',
          'platform': platform,
          'version': await UpdateService.currentVersion(),
        },
      );
      final values = _parse((res.data as Map<String, dynamic>)['flags']);
      if (generation != _generation) return;
      _values = values;

      final prefs = await SharedPreferences.getInstance();
      if (generation != _generation) return;
      await prefs.setString(_storageKey, jsonEncode(values));
    } catch (e) {
      debugPrint('[FeatureFlags] refresh skipped: $e');
    }
  }

  /// Forgets everything. Values can depend on the account, so they must not
  /// outlive the session.
  static Future<void> clear() async {
    _generation++;
    _values = const {};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (e) {
      debugPrint('[FeatureFlags] could not clear saved values: $e');
    }
  }

  static Map<String, bool> _parse(Object? json) => {
        for (final entry in (json as Map).entries)
          if (entry.value is bool) entry.key as String: entry.value as bool,
      };
}
