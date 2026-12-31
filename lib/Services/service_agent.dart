import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:mmobile/Enums/movie_type.dart';
import 'package:mmobile/Enums/recommendation_discovery_level.dart';
import 'package:mmobile/Objects/movie_watch_provider_group.dart';
import 'package:mmobile/Objects/recommendation_discovery_session.dart';
import 'package:mmobile/Objects/user_taste_profile.dart';
import 'package:mmobile/Services/remote_variables_client.dart';

class ServiceAgent {
  static dynamic state;
  static String baseUrl = "";
  static final Map<String, Future<http.Response>> _inFlightGets = {};
  static Future<_AuthorizationRecoveryResult>? _inFlightTokenRefresh;
  static String? _terminalRejectedRefreshToken;
  static const configuredBaseUrl = String.fromEnvironment(
    'MOVIEDIARY_API_BASE_URL',
  );
  static const baseUrlTimeout = Duration(seconds: 5);
  static const requestTimeout = Duration(seconds: 12);
  static const discoverySessionTimeout = Duration(seconds: 40);
  static const productionBaseUrl = 'https://mwebapi1.azurewebsites.net/api/';
  static const trustedProductionApiHosts = <String>{
    'mwebapi1.azurewebsites.net',
  };
  final http.Client? client;
  final RemoteVariablesClient remoteVariablesClient;
  final String baseUrlLocal = Platform.isAndroid
      ? 'http://10.0.2.2:5000/'
      : 'http://localhost:5000/';
  Future<ApiBaseUrlResolution>? _baseUrlResolutionFuture;
  ApiBaseUrlResolution? _lastBaseUrlResolution;

  ServiceAgent({this.client, RemoteVariablesClient? remoteVariablesClient})
    : remoteVariablesClient =
          remoteVariablesClient ?? RemoteVariablesClient(client: client) {
    if (baseUrl.isEmpty) {
      _baseUrlResolutionFuture = _resolveBaseUrl();
    }
  }

  ApiBaseUrlResolution? get lastBaseUrlResolution => _lastBaseUrlResolution;

  Future<ApiBaseUrlResolution> ensureBaseUrlConfigured({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && baseUrl.isNotEmpty) {
      return _lastBaseUrlResolution ??
          ApiBaseUrlResolution(
            url: _normalizeBaseUrl(baseUrl),
            source: ApiBaseUrlSource.explicitOverride,
          );
    }

    if (forceRefresh) {
      _baseUrlResolutionFuture = _resolveBaseUrl();
    }

    final resolution = await (_baseUrlResolutionFuture ??= _resolveBaseUrl());
    baseUrl = resolution.url;
    _lastBaseUrlResolution = resolution;
    return resolution;
  }

  Future<String> setBaseUrl() async =>
      (await ensureBaseUrlConfigured(forceRefresh: true)).url;

  Future<String> getBaseUrl() async => (await ensureBaseUrlConfigured()).url;

  Future<ApiBaseUrlResolution> _resolveBaseUrl() async {
    if (configuredBaseUrl.isNotEmpty) {
      final configured = resolveExplicitBaseUrl(
        configuredBaseUrl,
        allowLocalDevelopment: kDebugMode,
      );
      if (configured != null) {
        return ApiBaseUrlResolution(
          url: configured,
          source: ApiBaseUrlSource.explicitOverride,
        );
      }
      return _secureFallback(
        'MovieDiary ignored an unsafe build-time API setting.',
      );
    }

    if (kDebugMode) {
      return ApiBaseUrlResolution(
        url: _normalizeBaseUrl(baseUrlLocal),
        source: ApiBaseUrlSource.debugLocal,
      );
    }

    try {
      final variables = await remoteVariablesClient.fetch();
      final remoteUrl = resolveTrustedProductionBaseUrl(variables['apiUrl']);
      if (remoteUrl != null) {
        return ApiBaseUrlResolution(
          url: remoteUrl,
          source: ApiBaseUrlSource.remote,
        );
      }
      return _secureFallback(
        'MovieDiary ignored an unsafe remote connection setting.',
      );
    } catch (e) {
      debugPrint("Error fetching base URL from AWS: $e");
      return _secureFallback(
        'MovieDiary could not refresh its connection settings.',
      );
    }
  }

  ApiBaseUrlResolution _secureFallback(String reason) => ApiBaseUrlResolution(
    url: productionBaseUrl,
    source: ApiBaseUrlSource.secureFallback,
    recoveryMessage: reason,
  );

  @visibleForTesting
  static String? resolveTrustedProductionBaseUrl(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.hasPort && uri.port != 443) ||
        !trustedProductionApiHosts.contains(uri.host.toLowerCase())) {
      return null;
    }

    final path = uri.path.toLowerCase();
    if (path.isNotEmpty && path != '/' && path != '/api' && path != '/api/') {
      return null;
    }

    return uri.replace(path: '/api/', query: null, fragment: null).toString();
  }

  @visibleForTesting
  static String? resolveExplicitBaseUrl(
    String value, {
    required bool allowLocalDevelopment,
  }) {
    final production = resolveTrustedProductionBaseUrl(value);
    if (production != null) return production;

    if (!allowLocalDevelopment) return null;
    final uri = Uri.tryParse(value.trim());
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    final host = uri.host.toLowerCase();
    final isLocalHost =
        host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '10.0.2.2' ||
        host == '::1';
    if (!isLocalHost || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    return _normalizeBaseUrl(value);
  }

  static String _normalizeBaseUrl(String url) {
    final parsedUrl = Uri.parse(url);
    final emulatorSafeUrl =
        Platform.isAndroid && parsedUrl.host.toLowerCase() == 'localhost'
        ? parsedUrl.replace(host: '10.0.2.2').toString()
        : url;

    return emulatorSafeUrl.endsWith("/")
        ? emulatorSafeUrl
        : "$emulatorSafeUrl/";
  }

  checkAuthorization() {
    return get('Identity/CheckAuthorization');
  }

  login(String email, String password, {String? incognitoUserId}) {
    return post(
      'Identity/login',
      jsonEncode({
        'Email': email,
        'Password': password,
        if (incognitoUserId != null) 'IncognitoUserId': incognitoUserId,
      }),
    );
  }

  signInIncognito() {
    return post('Identity/SignUpIncognito', '');
  }

  signUp(
    String name,
    String email,
    String password, {
    String? incognitoUserId,
  }) {
    return post(
      'Identity/SignUp',
      jsonEncode({
        'Email': email,
        'Name': name,
        'Password': password,
        if (incognitoUserId != null) 'IncognitoUserId': incognitoUserId,
      }),
    );
  }

  googleLogin(String idToken, {String? incognitoUserId}) {
    return get(
      _authUri('Identity/GoogleLoginAndroid', {
        'idToken': idToken,
        if (incognitoUserId != null) 'incognitoUserId': incognitoUserId,
      }),
    );
  }

  googleLoginIOS(String idToken, {String? incognitoUserId}) {
    return get(
      _authUri('Identity/GoogleLoginIOS', {
        'idToken': idToken,
        if (incognitoUserId != null) 'incognitoUserId': incognitoUserId,
      }),
    );
  }

  appleLogin(String identityToken, String name, {String? incognitoUserId}) {
    return get(
      _authUri('Identity/AppleLogin', {
        'identityToken': identityToken,
        'name': name,
        if (incognitoUserId != null) 'incognitoUserId': incognitoUserId,
      }),
    );
  }

  String _authUri(String path, Map<String, String> params) {
    return Uri(path: path, queryParameters: params).toString();
  }

  getUserMovies(String userId) {
    return get('User/GetUserMovies?userId=$userId');
  }

  getUserRecommendations(String userId, MovieType type) {
    return get(
      'Recommendations/GetUserMoviesRecommendations?userId=$userId&movieType=${type.index}',
    );
  }

  getUserRecommendationsHistory(String userId) {
    return get(
      'Recommendations/GetUserMoviesRecommendationsHistory?userId=$userId',
    );
  }

  getRecommendationHistoryBatches(
    String userId, {
    int cursor = 0,
    int pageSize = 12,
  }) {
    return get(
      Uri(
        path: 'Recommendations/GetRecommendationHistoryBatches',
        queryParameters: {
          'userId': userId,
          'cursor': '$cursor',
          'pageSize': '$pageSize',
        },
      ).toString(),
    );
  }

  getRecommendationHistoryBatchDetail(String userId, String batchId) {
    return get(
      Uri(
        path: 'Recommendations/GetRecommendationHistoryBatchDetail',
        queryParameters: {'userId': userId, 'batchId': batchId},
      ).toString(),
    );
  }

  getLegacyRecommendationHistory(
    String userId, {
    int cursor = 0,
    int pageSize = 20,
  }) {
    return get(
      Uri(
        path: 'Recommendations/GetLegacyRecommendationHistory',
        queryParameters: {
          'userId': userId,
          'cursor': '$cursor',
          'pageSize': '$pageSize',
        },
      ).toString(),
    );
  }

  Future<UserTasteProfile> getUserTasteProfile(String userId) async {
    final response = await get(
      'Recommendations/GetUserTasteProfile?userId=$userId',
    );

    if (response.statusCode != 200) {
      throw HttpException(
        'Taste profile request failed with ${response.statusCode}',
      );
    }

    return UserTasteProfile.fromJson(jsonDecode(response.body));
  }

  Future<UserTasteProfile> regenerateUserTasteProfile(String userId) async {
    final response = await post(
      'Recommendations/RegenerateUserTasteProfile?userId=$userId',
      '',
    );

    if (response.statusCode != 200) {
      throw HttpException(
        'Taste profile regeneration failed with ${response.statusCode}',
      );
    }

    return UserTasteProfile.fromJson(jsonDecode(response.body));
  }

  Future<RecommendationDiscoverySession?> createDiscoverySession(
    String userId,
    MovieType movieType,
    RecommendationDiscoveryLevel discoveryLevel,
    int pageSize, {
    required String idempotencyKey,
    String? previousSessionId,
    Iterable<String> excludedMovieIds = const [],
  }) async {
    final excludedIds = excludedMovieIds
        .where((movieId) => movieId.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final response = await post(
      'Recommendations/CreateDiscoverySession',
      jsonEncode({
        'UserId': userId,
        'MovieType': movieType.index,
        'DiscoveryLevel': discoveryLevel.index,
        'PageSize': pageSize,
        'ClientRequestId': idempotencyKey,
        if (previousSessionId != null && previousSessionId.isNotEmpty)
          'PreviousSessionId': previousSessionId,
        if (excludedIds.isNotEmpty) 'ExcludedMovieIds': excludedIds,
      }),
      timeout: discoverySessionTimeout,
    );

    if (response.statusCode != 200) {
      return null;
    }

    return RecommendationDiscoverySession.fromJson(jsonDecode(response.body));
  }

  Future<RecommendationDiscoverySession?> getDiscoverySessionPage(
    String sessionId,
    int cursor,
    int pageSize,
  ) async {
    final response = await get(
      'Recommendations/GetDiscoverySessionPage?sessionId=$sessionId&cursor=$cursor&pageSize=$pageSize',
    );

    if (response.statusCode != 200) {
      return null;
    }

    return RecommendationDiscoverySession.fromJson(jsonDecode(response.body));
  }

  Future<RecommendationAllowance?> getRecommendationAllowance(
    String userId,
  ) async {
    final response = await get(
      'Recommendations/GetRecommendationAllowance?userId=$userId',
    );
    if (response.statusCode != 200) {
      return null;
    }
    return RecommendationAllowance.fromJson(jsonDecode(response.body));
  }

  getMovieRecommendationsByTitles(String titles, MovieType type) {
    return get(
      'Recommendations/GetMoviesRecommendationsByTitles?titles=$titles&movieType=${type.index}',
    );
  }

  getUserInfo(String userId) {
    return get('User/GetUserInfo?userId=$userId');
  }

  changeUserInfo(String userId, String name, String email) {
    return post(
      'User/ChangeUserInfo',
      jsonEncode(<String, String>{'Id': userId, 'Name': name, 'Email': email}),
    );
  }

  deleteUser(String userId, String feedback) {
    return post(
      'User/DeleteUserWithFeedback',
      jsonEncode(<String, String>{'Id': userId, 'Feedback': feedback}),
    );
  }

  changeUserPassword(String userId, String oldPassword, String newPassword) {
    return post(
      'User/ChangeUserPassword',
      jsonEncode(<String, String>{
        'UserId': userId,
        'OldPassword': oldPassword,
        'NewPassword': newPassword,
      }),
    );
  }

  clearUserMovies(String userId) {
    return get('User/ClearUserMovies?userId=$userId');
  }

  verifyPremiumPurchase({
    required String userId,
    required String platform,
    required String productId,
    required String verificationData,
    String? purchaseId,
  }) {
    return post(
      'User/VerifyPremiumPurchase',
      jsonEncode({
        'UserId': userId,
        'Platform': platform,
        'ProductId': productId,
        'VerificationData': verificationData,
        if (purchaseId != null && purchaseId.isNotEmpty)
          'PurchaseId': purchaseId,
      }),
    );
  }

  getMovie(String movieId) {
    return get('movies/GetMovie?id=$movieId');
  }

  Future<MovieWatchProviderGroup> getWhereToWatchGrouped(
    String movieId,
    String country,
  ) async {
    final response = await get(
      'movies/GetWhereToWatchGrouped?movieId=$movieId&country=$country',
    );

    if (response.statusCode != 200) {
      return MovieWatchProviderGroup.empty(movieId, country);
    }

    return MovieWatchProviderGroup.fromJson(jsonDecode(response.body));
  }

  getMoviesByIds(String ids) {
    return get('movies/GetMoviesByIds?ids=$ids');
  }

  reloadMoviePoster(String movieId) {
    return get('movies/ReloadMoviePoster?id=$movieId');
  }

  getMoviesLists(String userId) {
    return get('movies/GetMoviesListsStringValue?userId=$userId');
  }

  getStarterDeck({int perBucket = 20}) {
    return get('movies/GetStarterDeck?perBucket=$perBucket');
  }

  search(String query) {
    return get('movies/SearchByIndexedColumn?query=$query');
  }

  advancedSearch(String query) {
    return get('movies/AdvancedSearch?query=$query');
  }

  getPopularSearches({int limit = 6, int days = 30}) {
    return get('movies/GetPopularSearches?limit=$limit&days=$days');
  }

  ingestProductAnalytics(List<Map<String, dynamic>> events) {
    return post('Analytics/Ingest', jsonEncode({'events': events}));
  }

  rateMovie(String movieId, String userId, int movieRate) {
    return post(
      'User/RateMovie',
      jsonEncode({
        'MovieId': movieId,
        'UserId': userId,
        'MovieRate': movieRate,
      }),
    );
  }

  createUserMoviesList(String userId, String listName, int order) {
    return post(
      'Movies/CreateUserMoviesList',
      jsonEncode({'UserId': userId, 'Order': order, 'ListName': listName}),
    );
  }

  renameUserMoviesList(String userId, String oldName, String newName) {
    return post(
      'Movies/RenameUserMoviesList',
      jsonEncode({'UserId': userId, 'OldName': oldName, 'NewName': newName}),
    );
  }

  removeUserMoviesList(String userId, String listName) {
    return post(
      'Movies/RemoveUserMoviesList',
      jsonEncode({'UserId': userId, 'ListName': listName}),
    );
  }

  addMovieToList(String userId, String movieId, String listName) {
    return post(
      'Movies/AddMovieToList',
      jsonEncode({'UserId': userId, 'MovieId': movieId, 'ListName': listName}),
    );
  }

  removeMovieFromList(String userId, String movieId, String listName) {
    return post(
      'Movies/RemoveMovieFromList',
      jsonEncode({'UserId': userId, 'MovieId': movieId, 'ListName': listName}),
    );
  }

  Future<http.Response> get(String uri) async {
    var baseUri = baseUrl;

    if (baseUri == "") {
      baseUri = (await ensureBaseUrlConfigured()).url;
    }

    Map<String, String> headers = {};
    if (state != null) {
      headers.putIfAbsent(
        HttpHeaders.authorizationHeader,
        () => "Bearer ${state?.token}",
      );
    }

    final fullUri = Uri.parse(baseUri + uri);
    final authorization = headers[HttpHeaders.authorizationHeader] ?? '';
    final clientKey = client == null ? 'default' : identityHashCode(client);
    final requestKey = '$clientKey|$authorization|$fullUri';
    final existingRequest = _inFlightGets[requestKey];
    if (existingRequest != null) {
      return existingRequest;
    }

    late final Future<http.Response> request;
    request = _performGet(fullUri, headers).whenComplete(() {
      if (identical(_inFlightGets[requestKey], request)) {
        _inFlightGets.remove(requestKey);
      }
    });
    _inFlightGets[requestKey] = request;
    return request;
  }

  Future<http.Response> _performGet(
    Uri fullUri,
    Map<String, String> headers,
  ) async {
    var response = await _sendGet(fullUri, headers).timeout(requestTimeout);

    if (response.statusCode == 401) {
      headers.clear();
      final recovery = await _recoverAuthorization();
      if (recovery.recovered) {
        if (state != null) {
          headers.putIfAbsent(
            HttpHeaders.authorizationHeader,
            () => "Bearer ${state?.token}",
          );
        }

        response = await _sendGet(
          recovery.rewriteUri(fullUri),
          headers,
        ).timeout(requestTimeout);
      }
    }

    return response;
  }

  Future<http.Response> _sendGet(Uri uri, Map<String, String> headers) {
    return client?.get(uri, headers: headers) ??
        http.get(uri, headers: headers);
  }

  Future<http.Response> post(
    String uri,
    Object? postData, {
    Duration timeout = requestTimeout,
  }) async {
    var baseUri = baseUrl;

    if (baseUri == "") {
      baseUri = (await ensureBaseUrlConfigured()).url;
    }

    var headers = {'Content-Type': 'application/json; charset=UTF-8'};
    if (state != null) {
      headers.putIfAbsent(
        HttpHeaders.authorizationHeader,
        () => "Bearer ${state?.token}",
      );
    }

    final fullUri = Uri.parse(baseUri + uri);
    var response =
        await (client?.post(fullUri, body: postData, headers: headers) ??
                http.post(fullUri, body: postData, headers: headers))
            .timeout(timeout);

    if (response.statusCode == 401) {
      final recovery = await _recoverAuthorization();
      if (recovery.recovered) {
        final retryUri = recovery.rewriteUri(fullUri);
        final retryBody = recovery.rewriteBody(postData);
        response =
            await (client?.post(
                      retryUri,
                      body: retryBody,
                      headers: <String, String>{
                        'Content-Type': 'application/json; charset=UTF-8',
                        HttpHeaders.authorizationHeader:
                            "Bearer ${state?.token}",
                      },
                    ) ??
                    http.post(
                      retryUri,
                      body: retryBody,
                      headers: <String, String>{
                        'Content-Type': 'application/json; charset=UTF-8',
                        HttpHeaders.authorizationHeader:
                            "Bearer ${state?.token}",
                      },
                    ))
                .timeout(timeout);
      }
    }

    return response;
  }

  Future<bool> refreshAccessToken() async {
    return (await _recoverAuthorization()).recovered;
  }

  Future<_AuthorizationRecoveryResult> _recoverAuthorization() {
    final existingRefresh = _inFlightTokenRefresh;
    if (existingRefresh != null) {
      return existingRefresh;
    }

    late final Future<_AuthorizationRecoveryResult> refresh;
    refresh = _refreshAccessToken().whenComplete(() {
      if (identical(_inFlightTokenRefresh, refresh)) {
        _inFlightTokenRefresh = null;
      }
    });
    _inFlightTokenRefresh = refresh;
    return refresh;
  }

  Future<_AuthorizationRecoveryResult> _refreshAccessToken() async {
    var baseUri = baseUrl;

    if (baseUri == "") {
      baseUri = (await ensureBaseUrlConfigured()).url;
    }

    final rejectedToken = '${state?.refreshToken ?? ''}';
    if (rejectedToken.isEmpty ||
        rejectedToken == _terminalRejectedRefreshToken) {
      return const _AuthorizationRecoveryResult.failed();
    }

    var response = await _sendGet(
      Uri.parse('${baseUri}Identity/RefreshTokenMobile?token=$rejectedToken'),
      const {},
    ).timeout(requestTimeout);

    if (response.statusCode == 200) {
      final responseData = json.decode(response.body);
      await state?.setTokens(
        responseData['access_token'],
        responseData['refresh_token'],
      );
      _terminalRejectedRefreshToken = null;

      return const _AuthorizationRecoveryResult.recovered();
    }

    if (response.statusCode != 400 && response.statusCode != 401) {
      return const _AuthorizationRecoveryResult.failed();
    }

    _terminalRejectedRefreshToken = rejectedToken;
    final previousUserId = '${state?.userId ?? ''}';
    if (state?.isIncognitoMode == true) {
      final recovered = await state?.recoverExpiredAnonymousSession() == true;
      final currentUserId = '${state?.userId ?? ''}';
      if (recovered && currentUserId.isNotEmpty) {
        _terminalRejectedRefreshToken = null;
        return _AuthorizationRecoveryResult.recovered(
          previousUserId: previousUserId,
          currentUserId: currentUserId,
        );
      }
    } else {
      await state?.markStoredSessionExpired();
    }

    return const _AuthorizationRecoveryResult.failed();
  }

  static void resetAuthorizationRecovery() {
    _terminalRejectedRefreshToken = null;
  }
}

enum ApiBaseUrlSource { explicitOverride, debugLocal, remote, secureFallback }

@immutable
class ApiBaseUrlResolution {
  const ApiBaseUrlResolution({
    required this.url,
    required this.source,
    this.recoveryMessage,
  });

  final String url;
  final ApiBaseUrlSource source;
  final String? recoveryMessage;

  bool get recoveredFromConfigurationFailure => recoveryMessage != null;
}

String createRecommendationIdempotencyKey() {
  final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
      '${hex.substring(20)}';
}

class _AuthorizationRecoveryResult {
  const _AuthorizationRecoveryResult.failed()
    : recovered = false,
      previousUserId = null,
      currentUserId = null;

  const _AuthorizationRecoveryResult.recovered({
    this.previousUserId,
    this.currentUserId,
  }) : recovered = true;

  final bool recovered;
  final String? previousUserId;
  final String? currentUserId;

  bool get identityChanged =>
      recovered &&
      previousUserId != null &&
      previousUserId!.isNotEmpty &&
      currentUserId != null &&
      currentUserId!.isNotEmpty &&
      previousUserId != currentUserId;

  Uri rewriteUri(Uri uri) {
    if (!identityChanged) return uri;
    final rewritten = <String, String>{};
    uri.queryParameters.forEach((key, value) {
      rewritten[key] = value == previousUserId ? currentUserId! : value;
    });
    return uri.replace(queryParameters: rewritten);
  }

  Object? rewriteBody(Object? body) {
    if (!identityChanged || body is! String || body.trim().isEmpty) {
      return body;
    }
    try {
      final decoded = json.decode(body);
      return json.encode(_rewriteJson(decoded));
    } on FormatException {
      return body;
    }
  }

  Object? _rewriteJson(Object? value) {
    if (value is String) {
      return value == previousUserId ? currentUserId : value;
    }
    if (value is List) {
      return value.map(_rewriteJson).toList(growable: false);
    }
    if (value is Map) {
      return value.map((key, item) => MapEntry(key, _rewriteJson(item)));
    }
    return value;
  }
}
