import 'dart:convert';

import '../storage/token_storage.dart';
import 'api_config.dart';
import 'base_api_service.dart';

/// Builds the headers that let an image request reach the authenticated
/// personal-photo endpoint of OUR backend.
///
/// The token is sent only to the backend origin and only for `/photo/` paths:
/// product images and third-party hosts never receive it.
class ImageAuthHeaders {
  ImageAuthHeaders({
    String? backendBaseUrl,
    Future<String?> Function()? readToken,
    Future<void> Function()? refreshToken,
    DateTime Function()? now,
  }) : _backend = Uri.parse(backendBaseUrl ?? ApiConfig.baseUrl),
       _readToken = readToken ?? TokenStorage.getAccessToken,
       _refreshToken = refreshToken ?? _refreshWithBackend,
       _now = now ?? DateTime.now;

  /// Shared instance used by widgets that do not receive their own.
  static final ImageAuthHeaders shared = ImageAuthHeaders();

  static const _photoSegment = '/photo/';
  static const _expiryMargin = Duration(seconds: 30);

  final Uri _backend;
  final Future<String?> Function() _readToken;
  final Future<void> Function() _refreshToken;
  final DateTime Function() _now;

  static Future<void> _refreshWithBackend() => _TokenRefresher().refresh();

  /// Whether [url] is a protected photo of our backend (same origin).
  bool appliesTo(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasAuthority) return false;
    final sameOrigin =
        uri.scheme == _backend.scheme &&
        uri.host == _backend.host &&
        uri.port == _backend.port;
    return sameOrigin && uri.path.contains(_photoSegment);
  }

  /// Image cache key: the photo path plus its `v` version query, so a changed
  /// photo is fetched again. It never includes the token.
  String cacheKeyFor(String url) {
    if (!appliesTo(url)) return url;
    final uri = Uri.parse(url);
    final version = uri.queryParameters['v'];
    final query = version == null
        ? ''
        : '?v=${Uri.encodeQueryComponent(version)}';
    return '${uri.origin}${uri.path}$query';
  }

  /// `Authorization` header for [url], or an empty map when the URL is not a
  /// protected photo or no valid session token is available.
  Future<Map<String, String>> headersFor(String url) async {
    if (!appliesTo(url)) return const {};

    var token = await _readToken();
    if (token == null || _isExpired(token)) {
      try {
        await _refreshToken();
      } catch (_) {
        // No usable session: the widget falls back to initials.
        return const {};
      }
      token = await _readToken();
    }
    if (token == null || _isExpired(token)) return const {};
    return {'Authorization': 'Bearer $token'};
  }

  /// Reads the JWT `exp` claim. An unreadable token is left for the server to
  /// judge.
  bool _isExpired(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final exp = payload is Map ? payload['exp'] : null;
      if (exp is! num) return false;
      final expiresAt = DateTime.fromMillisecondsSinceEpoch(
        exp.toInt() * 1000,
        isUtc: true,
      );
      return !_now().toUtc().add(_expiryMargin).isBefore(expiresAt);
    } catch (_) {
      return false;
    }
  }
}

class _TokenRefresher extends BaseApiService {
  Future<void> refresh() => refreshAccessToken();
}
