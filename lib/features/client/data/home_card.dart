import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';

/// The one announcement the server can place on the home screen without a new
/// build. It is created from the admin panel.
class HomeCard {
  const HomeCard({
    required this.title,
    required this.endsAt,
    this.text,
    this.imageUrl,
    this.buttonLabel,
    this.buttonUrl,
  });

  final String title;
  final String? text;
  final Uri? imageUrl;
  final String? buttonLabel;
  final Uri? buttonUrl;

  /// The app hides the card at this moment even if it cannot reach the server.
  final DateTime endsAt;

  bool isVisibleAt(DateTime now) => now.isBefore(endsAt);

  factory HomeCard.fromJson(Map<String, dynamic> json) {
    final button = json['button'] as Map<String, dynamic>?;
    final url = _https(button?['url']);
    return HomeCard(
      title: json['title'] as String,
      text: json['text'] as String?,
      imageUrl: _https(json['imageUrl']),
      // A button that cannot open anything is not shown.
      buttonLabel: url == null ? null : button?['label'] as String?,
      buttonUrl: url,
      endsAt: DateTime.parse(json['endsAt'] as String),
    );
  }

  /// The server only accepts https; checked again here because the app opens it.
  static Uri? _https(Object? raw) {
    final uri = raw is String ? Uri.tryParse(raw) : null;
    return uri != null && uri.isScheme('https') && uri.host.isNotEmpty
        ? uri
        : null;
  }

  /// The current card, or null when there is none.
  ///
  /// Never throws: on any error it returns [fallback], so an announcement can
  /// never break the home screen.
  static Future<HomeCard?> fetch({HomeCard? fallback}) async {
    try {
      final platform = defaultTargetPlatform == TargetPlatform.android
          ? 'android'
          : 'ios';
      final res = await ApiClient.instance
          .get('/home-card', queryParameters: {'platform': platform});
      final card = (res.data as Map<String, dynamic>)['card'];
      return card == null
          ? null
          : HomeCard.fromJson(card as Map<String, dynamic>);
    } catch (e) {
      debugPrint('[HomeCard] skipped: $e');
      return fallback;
    }
  }
}
