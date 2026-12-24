import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewardshub_mobile/core/network/api_client.dart';
import 'package:rewardshub_mobile/features/client/data/home_card.dart';
import 'package:rewardshub_mobile/features/client/presentation/widgets/home_card_view.dart';

class _Backend implements HttpClientAdapter {
  _Backend(this.answer);

  final (int, Object?) Function() answer;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? data,
      Future<void>? cancel) async {
    requests.add(options);
    final (status, body) = answer();
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const json = {
    'id': '1',
    'title': 'Promo',
    'text': 'Dobles puntos',
    'imageUrl': null,
    'button': {'label': 'Ver más', 'url': 'https://rewardshub.com.mx/promo'},
    'endsAt': '2030-05-12T06:00:00.000Z',
  };

  _Backend serve((int, Object?) Function() answer) {
    final backend = _Backend(answer);
    ApiClient.instance.httpClientAdapter = backend;
    return backend;
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    ApiClient.init();
  });

  test('reads the card for its platform', () async {
    final backend = serve(() => (200, {'card': json}));
    final card = (await HomeCard.fetch())!;

    expect(backend.requests.single.path, '/home-card');
    expect(backend.requests.single.queryParameters, {'platform': 'android'});
    expect(card.title, 'Promo');
    expect(card.buttonUrl.toString(), 'https://rewardshub.com.mx/promo');
  });

  test('disappears at its end date without asking the server', () {
    final card = HomeCard.fromJson(json);
    expect(card.isVisibleAt(DateTime.utc(2030, 5, 12, 5, 59, 59)), isTrue);
    expect(card.isVisibleAt(DateTime.utc(2030, 5, 12, 6)), isFalse);
  });

  test('null when the server has none', () async {
    serve(() => (200, {'card': null}));
    expect(await HomeCard.fetch(fallback: HomeCard.fromJson(json)), isNull);
  });

  test('keeps the previous card on an error or an unknown answer', () async {
    final previous = HomeCard.fromJson(json);
    for (final answer in [
      (500, null),
      (404, {'message': 'x'}),
      (200, {'card': 'x'}),
      (200, {'card': <String, dynamic>{}}),
    ]) {
      serve(() => answer);
      expect(await HomeCard.fetch(fallback: previous), previous);
      expect(await HomeCard.fetch(), isNull);
    }
  });

  test('drops links that are not https', () {
    for (final url in ['http://x.com', 'javascript:alert(1)', 'tel:123', 'https:', '']) {
      final card = HomeCard.fromJson({
        ...json,
        'imageUrl': url,
        'button': {'label': 'Ver más', 'url': url},
      });
      expect(card.imageUrl, isNull, reason: url);
      expect(card.buttonLabel, isNull, reason: url);
    }
  });

  testWidgets('shows only what the card has', (tester) async {
    Future<void> show(HomeCard card) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: HomeCardView(card: card))));

    await show(HomeCard.fromJson(json));
    expect(find.text('Promo'), findsOneWidget);
    expect(find.text('Dobles puntos'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Ver más'), findsOneWidget);

    await show(HomeCard.fromJson({...json, 'text': null, 'button': null}));
    expect(find.text('Promo'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });
}
