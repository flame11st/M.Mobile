import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mmobile/Enums/movie_rate.dart';
import 'package:mmobile/Enums/movie_type.dart';
import 'package:mmobile/Objects/movie.dart';
import 'package:mmobile/Services/service_agent.dart';
import 'package:mmobile/Widgets/Providers/movies_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'rapid guest ratings survive restart and drain after API recovery',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final originalBaseUrl = ServiceAgent.baseUrl;
      final originalState = ServiceAgent.state;
      final originalDebugPrint = debugPrint;
      final syncLogs = <String>[];
      MoviesState? firstRun;
      MoviesState? restarted;

      ServiceAgent.baseUrl = 'http://127.0.0.1/';
      final ratingService = _RatingServiceAgent();

      addTearDown(() async {
        firstRun?.dispose();
        restarted?.dispose();
        debugPrint = originalDebugPrint;
        ServiceAgent.baseUrl = originalBaseUrl;
        ServiceAgent.state = originalState;
      });

      debugPrint = (message, {wrapWidth}) {
        if (message != null && message.startsWith('Guest rating sync')) {
          syncLogs.add(message);
        }
      };
      ServiceAgent.state = _GuestState();

      firstRun = MoviesState(storage: storage, serviceAgent: ratingService);
      await firstRun.cacheInitialization;

      await firstRun.queueAnonymousRatingSync('movie-0', MovieRate.liked);
      expect(await firstRun.retryPendingAnonymousRatingSyncs(), isFalse);

      await Future.wait([
        for (var index = 1; index < 10; index++)
          firstRun.queueAnonymousRatingSync('movie-$index', MovieRate.liked),
      ]);

      expect(firstRun.pendingAnonymousRatingSyncCount, 10);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(ratingService.requestBodies, hasLength(1));
      expect(syncLogs.where((log) => log.contains('queued retry')).length, 1);

      final persistedQueue =
          jsonDecode((await storage.read(key: 'pendingAnonymousRatingSyncs'))!)
              as List<dynamic>;
      expect(persistedQueue, hasLength(10));

      firstRun.dispose();
      firstRun = null;
      ratingService.acceptRatings = true;

      restarted = MoviesState(storage: storage, serviceAgent: ratingService);
      await restarted.cacheInitialization;
      await restarted.setCachedPendingAnonymousRatingSyncs();

      expect(restarted.pendingAnonymousRatingSyncCount, 10);
      expect(await restarted.retryPendingAnonymousRatingSyncs(), isTrue);
      expect(restarted.pendingAnonymousRatingSyncCount, 0);
      expect(await storage.read(key: 'pendingAnonymousRatingSyncs'), isNull);
      expect(
        ratingService.requestBodies
            .map((body) => body['MovieId'])
            .whereType<String>()
            .toSet(),
        hasLength(10),
      );
      expect(syncLogs.where((log) => log.contains('persisted 10')).length, 1);
    },
  );

  test(
    'guest recovery rebinds pending work and cached library ratings',
    () async {
      final cachedMovies = [
        _movie('liked', MovieRate.liked),
        _movie('watchlist', MovieRate.addedToWatchlist),
      ];
      FlutterSecureStorage.setMockInitialValues({
        'movies': jsonEncode(cachedMovies),
        'pendingAnonymousRatingSyncs': jsonEncode([
          {
            'movieId': 'pending',
            'movieRate': MovieRate.okay,
            'userId': 'old-guest',
            'attempts': 4,
            'updatedAt': DateTime(2026).toIso8601String(),
          },
        ]),
      });
      const storage = FlutterSecureStorage();
      final originalState = ServiceAgent.state;
      ServiceAgent.state = _GuestState()
        ..userId = 'new-guest'
        ..token = 'new-token'
        ..refreshToken = 'new-refresh';
      final movies = MoviesState(
        storage: storage,
        serviceAgent: _RatingServiceAgent(),
      );
      addTearDown(() {
        movies.dispose();
        ServiceAgent.state = originalState;
      });

      await movies.migrateAnonymousSession('old-guest', 'new-guest');

      final persisted =
          jsonDecode((await storage.read(key: 'pendingAnonymousRatingSyncs'))!)
              as List<dynamic>;
      expect(persisted.map((entry) => entry['movieId']).toSet(), {
        'pending',
        'liked',
        'watchlist',
      });
      expect(
        persisted.map((entry) => entry['userId']),
        everyElement('new-guest'),
      );
      expect(persisted.map((entry) => entry['attempts']), everyElement(0));
    },
  );

  test('in-flight guest recovery does not resubmit migrated ratings', () async {
    final updatedAt = DateTime(2026);
    FlutterSecureStorage.setMockInitialValues({
      'pendingAnonymousRatingSyncs': jsonEncode([
        {
          'movieId': 'pending',
          'movieRate': MovieRate.liked,
          'userId': 'old-guest',
          'attempts': 0,
          'updatedAt': updatedAt.toIso8601String(),
        },
      ]),
    });
    const storage = FlutterSecureStorage();
    final originalState = ServiceAgent.state;
    ServiceAgent.state = _GuestState()..userId = 'old-guest';
    late final MoviesState movies;
    final ratingService = _RecoveringRatingServiceAgent(() async {
      ServiceAgent.state = _GuestState()..userId = 'new-guest';
      await movies.migrateAnonymousSession('old-guest', 'new-guest');
    });
    movies = MoviesState(storage: storage, serviceAgent: ratingService);
    addTearDown(() {
      movies.dispose();
      ServiceAgent.state = originalState;
    });

    await movies.cacheInitialization;
    expect(await movies.retryPendingAnonymousRatingSyncs(), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(ratingService.requestBodies, hasLength(1));
    expect(movies.pendingAnonymousRatingSyncCount, 0);
    expect(await storage.read(key: 'pendingAnonymousRatingSyncs'), isNull);
  });
}

class _GuestState {
  String userId = 'guest-rating-sync-test';
  bool isIncognitoMode = true;
  String token = 'guest-token';
  String refreshToken = 'guest-refresh-token';
}

class _RatingServiceAgent extends ServiceAgent {
  bool acceptRatings = false;
  final List<Map<String, dynamic>> requestBodies = [];

  @override
  Future<http.Response> rateMovie(
    String movieId,
    String userId,
    int movieRate,
  ) async {
    requestBodies.add({
      'MovieId': movieId,
      'UserId': userId,
      'MovieRate': movieRate,
    });

    if (!acceptRatings) {
      throw TimeoutException('simulated guest rating timeout');
    }

    return http.Response('', 200);
  }
}

class _RecoveringRatingServiceAgent extends _RatingServiceAgent {
  _RecoveringRatingServiceAgent(this.onFirstRating) {
    acceptRatings = true;
  }

  final Future<void> Function() onFirstRating;

  @override
  Future<http.Response> rateMovie(
    String movieId,
    String userId,
    int movieRate,
  ) async {
    final response = await super.rateMovie(movieId, userId, movieRate);
    if (requestBodies.length == 1) {
      await onFirstRating();
    }
    return response;
  }
}

Movie _movie(String id, int movieRate) {
  return Movie(
    id: id,
    title: 'Movie $id',
    overview: '',
    tagline: null,
    posterPath: '',
    duration: 100,
    rating: 80,
    allVotes: 10,
    likedVotes: 8,
    dislikedVotes: 2,
    countries: 'US',
    actors: const [],
    directors: const [],
    genres: const ['Drama'],
    movieRate: movieRate,
    movieType: MovieType.movie,
    releaseDate: DateTime(2020),
    averageTimeOfEpisode: 0,
    inProduction: false,
    seasonsCount: 0,
    imdbRate: 8,
    imdbVotes: 100,
  );
}
