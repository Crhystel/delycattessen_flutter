import 'dart:convert';

import 'package:delycattessen_flutter/core/network/image_auth_headers.dart';
import 'package:flutter_test/flutter_test.dart';

const _backend = 'https://api.delycattessen.test/api';
const _photo = '$_backend/users/children/7/photo/?v=1700000000';

final _now = DateTime.utc(2026, 1, 1, 12);

/// Unsigned JWT whose `exp` is [secondsFromNow] after [_now].
String _jwt(int secondsFromNow) {
  String part(Map<String, dynamic> map) =>
      base64Url.encode(utf8.encode(jsonEncode(map))).replaceAll('=', '');
  final exp = _now.millisecondsSinceEpoch ~/ 1000 + secondsFromNow;
  return '${part({'alg': 'none'})}.${part({'exp': exp})}.sig';
}

class _Session {
  _Session(this.token);
  String? token;
  String? tokenAfterRefresh;
  bool refreshFails = false;
  int refreshes = 0;

  ImageAuthHeaders get headers => ImageAuthHeaders(
    backendBaseUrl: _backend,
    readToken: () async => token,
    refreshToken: () async {
      refreshes++;
      if (refreshFails) throw Exception('refresh rejected');
      token = tokenAfterRefresh;
    },
    now: () => _now,
  );
}

void main() {
  group('headersFor', () {
    test('adds the Bearer token for a backend /photo/ URL', () async {
      final token = _jwt(3600);
      final session = _Session(token);

      expect(await session.headers.headersFor(_photo), {
        'Authorization': 'Bearer $token',
      });
      expect(session.refreshes, 0);
    });

    test('sends nothing for a public /media/ URL of the backend', () async {
      final session = _Session(_jwt(3600));

      final headers = await session.headers.headersFor(
        'https://api.delycattessen.test/media/products/pizza.jpg',
      );

      expect(headers, isEmpty);
    });

    test('never sends the token to a third-party host', () async {
      final session = _Session(_jwt(3600));

      for (final url in [
        'https://cdn.other.test/api/users/children/7/photo/?v=1',
        'https://api.delycattessen.test.evil.test/api/x/photo/',
        'http://api.delycattessen.test/api/users/children/7/photo/',
        'https://api.delycattessen.test:8443/api/users/children/7/photo/',
      ]) {
        expect(await session.headers.headersFor(url), isEmpty, reason: url);
      }
    });

    test('returns nothing when there is no token and refresh fails', () async {
      final session = _Session(null)..refreshFails = true;

      expect(await session.headers.headersFor(_photo), isEmpty);
      expect(session.refreshes, 1);
    });

    test('refreshes once when the token is expired', () async {
      final fresh = _jwt(3600);
      final session = _Session(_jwt(-10))..tokenAfterRefresh = fresh;

      expect(await session.headers.headersFor(_photo), {
        'Authorization': 'Bearer $fresh',
      });
      expect(session.refreshes, 1);
    });

    test('refreshes when the token is about to expire', () async {
      final session = _Session(_jwt(5))..tokenAfterRefresh = _jwt(3600);

      await session.headers.headersFor(_photo);

      expect(session.refreshes, 1);
    });

    test('returns nothing when refresh leaves an expired token', () async {
      final session = _Session(_jwt(-10))..tokenAfterRefresh = _jwt(-5);

      expect(await session.headers.headersFor(_photo), isEmpty);
      expect(session.refreshes, 1);
    });

    test('does not try to refresh for URLs that need no token', () async {
      final session = _Session(null);

      await session.headers.headersFor('https://cdn.other.test/a.jpg');

      expect(session.refreshes, 0);
    });

    test('an unreadable token is left for the server to judge', () async {
      final session = _Session('opaque-token');

      expect(await session.headers.headersFor(_photo), {
        'Authorization': 'Bearer opaque-token',
      });
      expect(session.refreshes, 0);
    });
  });

  group('cacheKeyFor', () {
    final helper = _Session(null).headers;

    test('keeps the ?v= version so a changed photo busts the cache', () {
      expect(
        helper.cacheKeyFor(_photo),
        isNot(helper.cacheKeyFor('$_backend/users/children/7/photo/?v=1800')),
      );
      expect(helper.cacheKeyFor(_photo), contains('v=1700000000'));
    });

    test('drops unrelated query parameters such as a token', () {
      final key = helper.cacheKeyFor('$_photo&token=secret&access=secret');

      expect(key, '$_backend/users/children/7/photo/?v=1700000000');
      expect(key, isNot(contains('secret')));
    });

    test('leaves public and third-party URLs unchanged', () {
      const media = 'https://api.delycattessen.test/media/a.jpg?x=1';
      const other = 'https://cdn.other.test/a.jpg?v=2';

      expect(helper.cacheKeyFor(media), media);
      expect(helper.cacheKeyFor(other), other);
    });
  });
}
