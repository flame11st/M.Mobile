import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mmobile/Enums/movie_type.dart';
import 'package:mmobile/Enums/recommendation_discovery_level.dart';

class Movie {
  final String id;
  String title;
  String overview;
  String? tagline;
  String posterPath;
  int duration;
  int rating;
  int allVotes;
  int likedVotes;
  int dislikedVotes;
  String countries;
  List<String> actors;
  List<String> directors;
  List<String> genres;
  int movieRate;
  MovieType movieType;
  DateTime releaseDate;
  DateTime? updated;
  int averageTimeOfEpisode;
  bool inProduction;
  int seasonsCount;
  double imdbRate;
  int imdbVotes;
  String? scoreSource;
  double? scoreValue;
  String? scoreScale;
  int? scoreCount;
  int recommendationMatchPercent;
  String? recommendationMatchLabel;
  double recommendationRankScore;
  String? recommendationReason;
  String? recommendationScoreVersion;
  String? recommendationPromptVersion;
  DateTime? recommendationGeneratedAt;
  RecommendationDiscoveryLevel? recommendationDiscoveryLevel;

  updateMovie(Movie updatedMovie) {
    if (updatedMovie.id != id) return;

    title = updatedMovie.title;
    overview = updatedMovie.overview;
    tagline = updatedMovie.tagline;
    posterPath = updatedMovie.posterPath;
    duration = updatedMovie.duration;
    rating = updatedMovie.rating;
    allVotes = updatedMovie.allVotes;
    likedVotes = updatedMovie.likedVotes;
    dislikedVotes = updatedMovie.dislikedVotes;
    countries = updatedMovie.countries;
    actors = updatedMovie.actors;
    directors = updatedMovie.directors;
    genres = updatedMovie.genres;
    movieRate = updatedMovie.movieRate;
    movieType = updatedMovie.movieType;
    releaseDate = updatedMovie.releaseDate;
    averageTimeOfEpisode = updatedMovie.averageTimeOfEpisode;
    inProduction = updatedMovie.inProduction;
    seasonsCount = updatedMovie.seasonsCount;
    imdbRate = updatedMovie.imdbRate;
    imdbVotes = updatedMovie.imdbVotes;
    scoreSource = updatedMovie.scoreSource;
    scoreValue = updatedMovie.scoreValue;
    scoreScale = updatedMovie.scoreScale;
    scoreCount = updatedMovie.scoreCount;
    recommendationMatchPercent = updatedMovie.recommendationMatchPercent;
    recommendationMatchLabel = updatedMovie.recommendationMatchLabel;
    recommendationRankScore = updatedMovie.recommendationRankScore;
    recommendationReason = updatedMovie.recommendationReason;
    recommendationScoreVersion = updatedMovie.recommendationScoreVersion;
    recommendationPromptVersion = updatedMovie.recommendationPromptVersion;
    recommendationGeneratedAt = updatedMovie.recommendationGeneratedAt;
    recommendationDiscoveryLevel = updatedMovie.recommendationDiscoveryLevel;
    updated = updatedMovie.updated;
  }

  Movie({
    required this.id,
    required this.title,
    required this.overview,
    required this.tagline,
    required this.posterPath,
    required this.duration,
    required this.rating,
    required this.allVotes,
    required this.likedVotes,
    required this.dislikedVotes,
    required this.countries,
    required this.actors,
    required this.directors,
    required this.genres,
    required this.movieRate,
    required this.movieType,
    required this.releaseDate,
    required this.averageTimeOfEpisode,
    required this.inProduction,
    required this.seasonsCount,
    required this.imdbRate,
    required this.imdbVotes,
    this.scoreSource,
    this.scoreValue,
    this.scoreScale,
    this.scoreCount,
    this.recommendationMatchPercent = 0,
    this.recommendationMatchLabel,
    this.recommendationRankScore = 0,
    this.recommendationReason,
    this.recommendationScoreVersion,
    this.recommendationPromptVersion,
    this.recommendationGeneratedAt,
    this.recommendationDiscoveryLevel,
    this.updated,
  });

  factory Movie.fromJson(Map<String, dynamic> json) {
    final id = _string(json['id']);
    if (id.isEmpty) {
      throw const FormatException('Movie id is missing.');
    }

    final actors = _stringList(json['actors']);
    final directors = _stringList(json['directors']);
    final genres = _stringList(json['genres']);
    final updated = _nullableDateTime(json['updated']);
    final rawImdbRate = _double(json['imdbRate']);
    final imdbRate = rawImdbRate > 10 ? rawImdbRate / 10 : rawImdbRate;
    final imdbVotes = _int(json['imdbVotes']);
    final likedVotes = _int(json['likedVotes']);
    final dislikedVotes = _int(json['unlikedVotes']);
    final movieDiaryVoteCount = likedVotes + dislikedVotes;
    final explicitScoreSource = _nullableString(json['scoreSource']);
    final explicitScoreValue = _nullableDouble(json['scoreValue']);
    final explicitScoreScale = _nullableString(json['scoreScale']);
    final explicitScoreCount = _nullableInt(json['scoreCount']);
    //
    // if (json['title'] == 'The Grand Budapest Hotel') {
    //   likedVotes = 103000;
    //   dislikedVotes = 9358;
    // }

    return Movie(
      id: id,
      title: _string(json['title'], fallback: 'Untitled'),
      tagline: _nullableString(json['tagline']),
      overview: _string(json['overview']),
      posterPath: '${json['posterPath'] ?? ''}'.trim(),
      genres: genres,
      releaseDate: _dateTime(json['releaseDate']),
      duration: _int(json['duration']),
      rating: getMovieRating(likedVotes, dislikedVotes),
      allVotes: likedVotes + dislikedVotes,
      likedVotes: likedVotes,
      dislikedVotes: dislikedVotes,
      movieRate: _int(json['movieRate']),
      movieType: _enumValue(
        MovieType.values,
        json['movieType'],
        MovieType.movie,
      ),
      countries: _string(json['countries']),
      actors: actors,
      directors: directors,
      seasonsCount: _int(json['seasonsCount']),
      averageTimeOfEpisode: _int(json['averageTimeOfEpisode']),
      inProduction: _bool(json['inProduction']),
      imdbRate: imdbRate,
      imdbVotes: imdbVotes,
      scoreSource:
          explicitScoreSource ??
          (movieDiaryVoteCount > 0
              ? 'MovieDiary'
              : imdbRate > 0 && imdbVotes > 0
              ? 'IMDb'
              : null),
      scoreValue: explicitScoreSource != null
          ? explicitScoreValue
          : movieDiaryVoteCount > 0
          ? getMovieRating(likedVotes, dislikedVotes).toDouble()
          : imdbRate > 0 && imdbVotes > 0
          ? imdbRate
          : null,
      scoreScale: explicitScoreSource != null
          ? explicitScoreScale
          : movieDiaryVoteCount > 0
          ? 'percent'
          : imdbRate > 0 && imdbVotes > 0
          ? '10'
          : null,
      scoreCount: explicitScoreSource != null
          ? explicitScoreCount
          : movieDiaryVoteCount > 0
          ? movieDiaryVoteCount
          : imdbRate > 0 && imdbVotes > 0
          ? imdbVotes
          : null,
      recommendationMatchPercent: _int(json['recommendationMatchPercent']),
      recommendationMatchLabel: _readRecommendationMatchLabel(json),
      recommendationRankScore: _double(json['recommendationRankScore']),
      recommendationReason: _nullableString(json['recommendationReason']),
      recommendationScoreVersion: _nullableString(
        json['recommendationScoreVersion'],
      ),
      recommendationPromptVersion: _nullableString(
        json['recommendationPromptVersion'],
      ),
      recommendationGeneratedAt: _nullableDateTime(
        json['recommendationGeneratedAt'],
      ),
      recommendationDiscoveryLevel: _nullableEnumValue(
        RecommendationDiscoveryLevel.values,
        json['recommendationDiscoveryLevel'],
      ),
      updated: updated,
    );
  }

  static List<Movie> parseList(dynamic value, {required String source}) {
    dynamic decoded = value;
    if (decoded is String) {
      try {
        decoded = jsonDecode(decoded);
      } catch (error) {
        debugPrint('$source movie list was not valid JSON: $error');
        return const <Movie>[];
      }
    }
    if (decoded is! Iterable) {
      debugPrint('$source movie list was not iterable.');
      return const <Movie>[];
    }

    final movies = <Movie>[];
    var index = 0;
    for (final item in decoded) {
      try {
        final dynamic decodedItem = item is String ? jsonDecode(item) : item;
        if (decodedItem is! Map) {
          throw const FormatException('Movie entry is not an object.');
        }
        movies.add(Movie.fromJson(Map<String, dynamic>.from(decodedItem)));
      } catch (error) {
        debugPrint('$source movie[$index] skipped: $error');
      }
      index += 1;
    }
    return List<Movie>.unmodifiable(movies);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'tagline': tagline,
    'overview': overview,
    'posterPath': posterPath,
    'genres': jsonEncode(genres),
    'releaseDate': releaseDate.toString(),
    'duration': duration,
    'likedVotes': likedVotes,
    'unlikedVotes': dislikedVotes,
    'movieRate': movieRate,
    'movieType': movieType.index,
    'countries': countries,
    'actors': jsonEncode(actors),
    'directors': jsonEncode(directors),
    'seasonsCount': seasonsCount,
    'averageTimeOfEpisode': averageTimeOfEpisode,
    'inProduction': inProduction,
    'imdbRate': imdbRate,
    'imdbVotes': imdbVotes,
    'scoreSource': scoreSource,
    'scoreValue': scoreValue,
    'scoreScale': scoreScale,
    'scoreCount': scoreCount,
    'recommendationMatchPercent': recommendationMatchPercent,
    'recommendationMatchLabel': recommendationMatchLabel,
    'recommendationRankScore': recommendationRankScore,
    'recommendationReason': recommendationReason,
    'recommendationScoreVersion': recommendationScoreVersion,
    'recommendationPromptVersion': recommendationPromptVersion,
    'recommendationGeneratedAt': recommendationGeneratedAt?.toIso8601String(),
    'recommendationDiscoveryLevel': recommendationDiscoveryLevel?.index,
    'updated': updated?.toIso8601String(),
  };

  static String? _readRecommendationMatchLabel(Map<String, dynamic> json) {
    final label = '${json['recommendationMatchLabel'] ?? ''}'.trim();
    if (label.isNotEmpty) {
      return label;
    }

    final legacyPercent = _nullableDouble(json['recommendationMatchPercent']);
    return legacyPercent != null && legacyPercent > 0
        ? 'Worth exploring'
        : null;
  }

  static String? _nullableString(dynamic value) {
    final normalized = '${value ?? ''}'.trim();
    return normalized.isEmpty || normalized.toLowerCase() == 'null'
        ? null
        : normalized;
  }

  static String _string(dynamic value, {String fallback = ''}) {
    final normalized = '${value ?? ''}'.trim();
    return normalized.isEmpty || normalized.toLowerCase() == 'null'
        ? fallback
        : normalized;
  }

  static int _int(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}'.trim()) ?? 0;
  }

  static int? _nullableInt(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    return int.tryParse('$value'.trim());
  }

  static double _double(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}'.trim()) ?? 0;
  }

  static double? _nullableDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse('$value'.trim());
  }

  static bool _bool(dynamic value) {
    if (value is bool) return value;
    final normalized = '${value ?? ''}'.trim().toLowerCase();
    return normalized == 'true' || normalized == '1';
  }

  static DateTime _dateTime(dynamic value) {
    return _nullableDateTime(value) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  static DateTime? _nullableDateTime(dynamic value) {
    final normalized = '${value ?? ''}'.trim();
    if (normalized.isEmpty || normalized.toLowerCase() == 'null') return null;
    return DateTime.tryParse(normalized);
  }

  static List<String> _stringList(dynamic value) {
    dynamic decoded = value;
    if (decoded is String) {
      if (decoded.trim().isEmpty) return const <String>[];
      try {
        decoded = jsonDecode(decoded);
      } catch (_) {
        return const <String>[];
      }
    }
    if (decoded is! Iterable) return const <String>[];
    return decoded
        .map((item) => _string(item))
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  static T _enumValue<T>(List<T> values, dynamic value, T fallback) {
    final index = _nullableInt(value);
    return index != null && index >= 0 && index < values.length
        ? values[index]
        : fallback;
  }

  static T? _nullableEnumValue<T>(List<T> values, dynamic value) {
    if (value == null) return null;
    final index = _nullableInt(value);
    return index != null && index >= 0 && index < values.length
        ? values[index]
        : null;
  }

  static int getMovieRating(int likedVotes, int dislikedVotes) {
    final result = likedVotes + dislikedVotes != 0
        ? (100 / (likedVotes + dislikedVotes)) * likedVotes
        : 0;

    return result.toInt();
  }
}
