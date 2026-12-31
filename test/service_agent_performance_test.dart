import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mmobile/Enums/movie_type.dart';
import 'package:mmobile/Enums/recommendation_discovery_level.dart';
import 'package:mmobile/Services/service_agent.dart';
import 'package:mmobile/Widgets/m_home.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String previousBaseUrl;
  late dynamic previousState;

  setUp(() {
    previousBaseUrl = ServiceAgent.baseUrl;
    previousState = ServiceAgent.state;
    ServiceAgent.baseUrl = 'https://moviediary.test/api/';
    ServiceAgent.state = null;
    ServiceAgent.resetAuthorizationRecovery();
  });

  tearDown(() {
    ServiceAgent.baseUrl = previousBaseUrl;
    ServiceAgent.state = previousState;
    ServiceAgent.resetAuthorizationRecovery();
  });

  group('production API configuration', () {
    test('accepts only the HTTPS allowlisted production host', () {
      expect(
        ServiceAgent.resolveTrustedProductionBaseUrl(
          'https://mwebapi1.azurewebsites.net',
        ),
        ServiceAgent.productionBaseUrl,
      );
      expect(
        ServiceAgent.resolveTrustedProductionBaseUrl(
          'https://MWEBAPI1.azurewebsites.net/api/',
        ),
        ServiceAgent.productionBaseUrl,
      );
      expect(
        ServiceAgent.resolveTrustedProductionBaseUrl(
          'https://mwebapi1.azurewebsites.net:443/api',
        ),
        ServiceAgent.productionBaseUrl,
      );
      expect(
        ServiceAgent.resolveTrustedProductionBaseUrl(
          ServiceAgent.productionBaseUrl,
        ),
        ServiceAgent.productionBaseUrl,
      );
    });

    test('rejects cleartext, malicious, and malformed remote values', () {
      const rejected = <Object?>[
        null,
        '',
        'not a URL',
        'http://mwebapi1.azurewebsites.net',
        'https://evil.example/api/',
        'https://mwebapi1.azurewebsites.net.evil.example/api/',
        'https://mwebapi1.azurewebsites.net@evil.example/api/',
        'https://evil.example@mwebapi1.azurewebsites.net/api/',
        'https://mwebapi1.azurewebsites.net:444/api/',
        'https://mwebapi1.azurewebsites.net/admin/',
        'https://mwebapi1.azurewebsites.net/api/?redirect=evil',
        'https://mwebapi1.azurewebsites.net/api/#fragment',
        42,
        <String, Object?>{'host': 'mwebapi1.azurewebsites.net'},
      ];

      for (final value in rejected) {
        expect(
          ServiceAgent.resolveTrustedProductionBaseUrl(value),
          isNull,
          reason: '$value must not become an authenticated API destination',
        );
      }
    });

    test('local cleartext override is debug-only and host-bounded', () {
      expect(
        ServiceAgent.resolveExplicitBaseUrl(
          'http://10.0.2.2:5000/',
          allowLocalDevelopment: true,
        ),
        'http://10.0.2.2:5000/',
      );
      expect(
        ServiceAgent.resolveExplicitBaseUrl(
          'http://10.0.2.2:5000/',
          allowLocalDevelopment: false,
        ),
        isNull,
      );
      expect(
        ServiceAgent.resolveExplicitBaseUrl(
          'http://216.197.88.215/',
          allowLocalDevelopment: true,
        ),
        isNull,
      );
      expect(
        ServiceAgent.resolveExplicitBaseUrl(
          'https://evil.example/',
          allowLocalDevelopment: true,
        ),
        isNull,
      );
    });
  });

  testWidgets(
    'recoverable connection notice is compact, accessible, and retryable',
    (tester) async {
      var retries = 0;
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              textScaler: TextScaler.linear(1.2),
            ),
            child: Scaffold(
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ApiConnectionNotice(
                    message:
                        'MovieDiary is using its secure backup connection because connection settings could not be refreshed.',
                    onRetry: () => retries++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Connection protected'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Try Again'));
      expect(retries, 1);

      await tester.pumpWidget(
        MaterialApp(
          home: ApiConnectionNotice(
            message: 'Using the secure backup connection.',
            retrying: true,
            onRetry: () => retries++,
          ),
        ),
      );
      expect(find.text('Refreshing'), findsOneWidget);
      expect(
        tester.widget<TextButton>(find.byType(TextButton)).onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('identical in-flight GETs share one transport request only', () async {
    var transportCalls = 0;
    final responseCompleter = Completer<http.Response>();
    final client = MockClient((request) {
      transportCalls++;
      return responseCompleter.future;
    });
    final agent = ServiceAgent(client: client);

    final first = agent.get('movies/GetMovie?id=one');
    final duplicate = agent.get('movies/GetMovie?id=one');
    await Future<void>.delayed(Duration.zero);

    expect(transportCalls, 1);
    responseCompleter.complete(http.Response('{"id":"one"}', 200));
    final responses = await Future.wait([first, duplicate]);
    expect(responses.map((response) => response.statusCode), everyElement(200));

    await agent.get('movies/GetMovie?id=one');
    expect(
      transportCalls,
      2,
      reason:
          'Only concurrent work is coalesced; later refreshes remain fresh.',
    );
  });

  test('different GETs and mutations are never coalesced', () async {
    var transportCalls = 0;
    final client = MockClient((request) async {
      transportCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return http.Response('{}', 200);
    });
    final agent = ServiceAgent(client: client);

    await Future.wait([
      agent.get('movies/GetMovie?id=one'),
      agent.get('movies/GetMovie?id=two'),
    ]);
    expect(transportCalls, 2);

    await Future.wait([
      agent.post('User/RateMovie', '{"movieId":"one"}'),
      agent.post('User/RateMovie', '{"movieId":"one"}'),
    ]);
    expect(transportCalls, 4);
  });

  test('discovery requests carry a UUID and use the deck deadline', () async {
    late Map<String, dynamic> body;
    final client = MockClient((request) async {
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response('', 500);
    });
    final agent = ServiceAgent(client: client);
    final requestId = createRecommendationIdempotencyKey();

    final response = await agent.createDiscoverySession(
      '11111111-1111-4111-8111-111111111111',
      MovieType.movie,
      RecommendationDiscoveryLevel.balanced,
      10,
      idempotencyKey: requestId,
    );

    expect(response, isNull);
    expect(body['ClientRequestId'], requestId);
    expect(
      requestId,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(ServiceAgent.discoverySessionTimeout, const Duration(seconds: 40));
  });

  test(
    'concurrent 401s share one rejected refresh and rewrite guest identity once',
    () async {
      final guest = _RecoveringGuestState();
      ServiceAgent.state = guest;
      var refreshCalls = 0;
      final attempts = <String, int>{};
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/Identity/RefreshTokenMobile')) {
          refreshCalls++;
          return http.Response('Invalid refresh token.', 400);
        }

        final key = request.url.path;
        attempts[key] = (attempts[key] ?? 0) + 1;
        final authorization = request.headers['authorization'];
        if (authorization == 'Bearer old-access') {
          return http.Response('', 401);
        }

        expect(authorization, 'Bearer new-access');
        expect(request.url.queryParameters['userId'], 'new-guest');
        return http.Response('[]', 200);
      });
      final agent = ServiceAgent(client: client);

      final responses = await Future.wait([
        agent.get('User/GetUserMovies?userId=old-guest'),
        agent.get('movies/GetMoviesListsStringValue?userId=old-guest'),
      ]);

      expect(
        responses.map((response) => response.statusCode),
        everyElement(200),
      );
      expect(refreshCalls, 1);
      expect(guest.recoveryCalls, 1);
      expect(attempts.values, everyElement(2));
    },
  );

  test(
    'a rejected signed-in refresh is terminal for the current token',
    () async {
      final signedIn = _ExpiredSignedInState();
      ServiceAgent.state = signedIn;
      var refreshCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/Identity/RefreshTokenMobile')) {
          refreshCalls++;
          return http.Response('Invalid refresh token.', 400);
        }
        return http.Response('', 401);
      });
      final agent = ServiceAgent(client: client);

      expect(
        (await agent.get('User/GetUserMovies?userId=user')).statusCode,
        401,
      );
      expect(
        (await agent.get('User/GetUserMovies?userId=user')).statusCode,
        401,
      );

      expect(refreshCalls, 1);
      expect(signedIn.expiredCalls, 1);
    },
  );
}

class _RecoveringGuestState {
  String token = 'old-access';
  String refreshToken = 'old-refresh';
  String userId = 'old-guest';
  bool isIncognitoMode = true;
  int recoveryCalls = 0;

  Future<bool> recoverExpiredAnonymousSession() async {
    recoveryCalls++;
    token = 'new-access';
    refreshToken = 'new-refresh';
    userId = 'new-guest';
    return true;
  }

  Future<void> setTokens(String access, String refresh) async {
    token = access;
    refreshToken = refresh;
  }

  Future<void> markStoredSessionExpired() async {}
}

class _ExpiredSignedInState {
  String token = 'expired-access';
  String refreshToken = 'expired-refresh';
  String userId = 'user';
  bool isIncognitoMode = false;
  int expiredCalls = 0;

  Future<void> setTokens(String access, String refresh) async {
    token = access;
    refreshToken = refresh;
  }

  Future<void> markStoredSessionExpired() async {
    expiredCalls++;
  }
}
