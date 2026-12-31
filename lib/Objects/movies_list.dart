import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mmobile/Enums/movie_list_type.dart';
import 'package:mmobile/Objects/movie.dart';

class MoviesList {
  String name;
  final int order;
  final MovieListType movieListType;
  final String? sourceKey;
  final DateTime? sourceUpdatedAt;
  List<Movie> listMovies;

  MoviesList({
    required this.name,
    required this.order,
    required this.listMovies,
    required this.movieListType,
    this.sourceKey,
    this.sourceUpdatedAt,
  });

  factory MoviesList.fromJson(Map<String, dynamic> json) {
    final typeIndex = _int(json['movieListType']);

    return MoviesList(
      name: _string(json['name'], fallback: 'Untitled list'),
      order: _int(json['order']),
      movieListType: typeIndex >= 0 && typeIndex < MovieListType.values.length
          ? MovieListType.values[typeIndex]
          : MovieListType.external,
      sourceKey: _readSourceKey(json),
      sourceUpdatedAt: _readSourceUpdatedAt(json),
      listMovies: Movie.parseList(
        json['listMovies'],
        source: 'Movies list ${_string(json['name'], fallback: 'untitled')}',
      ),
    );
  }

  static List<MoviesList> parseList(dynamic value, {required String source}) {
    dynamic decoded = value;
    if (decoded is String) {
      try {
        decoded = jsonDecode(decoded);
      } catch (error) {
        debugPrint('$source list payload was not valid JSON: $error');
        return const <MoviesList>[];
      }
    }
    if (decoded is! Iterable) {
      debugPrint('$source list payload was not iterable.');
      return const <MoviesList>[];
    }

    final lists = <MoviesList>[];
    var index = 0;
    for (final item in decoded) {
      try {
        final dynamic decodedItem = item is String ? jsonDecode(item) : item;
        if (decodedItem is! Map) {
          throw const FormatException('List entry is not an object.');
        }
        lists.add(MoviesList.fromJson(Map<String, dynamic>.from(decodedItem)));
      } catch (error) {
        debugPrint('$source list[$index] skipped: $error');
      }
      index += 1;
    }
    return List<MoviesList>.unmodifiable(lists);
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'order': order,
    'listMovies': json.encode(listMovies),
    'movieListType': movieListType.index,
    if (sourceKey != null) 'sourceKey': sourceKey,
    if (sourceUpdatedAt != null)
      'sourceUpdatedAt': sourceUpdatedAt!.toUtc().toIso8601String(),
  };

  static String? _readSourceKey(Map<String, dynamic> json) {
    final value = json['sourceKey'] ?? json['source'] ?? json['provider'];
    final normalized = value?.toString().trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  static DateTime? _readSourceUpdatedAt(Map<String, dynamic> json) {
    final value =
        json['sourceUpdatedAt'] ??
        json['sourceUpdated'] ??
        json['updatedAt'] ??
        json['updated'];
    return value == null ? null : DateTime.tryParse(value.toString());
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
}
