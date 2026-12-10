import 'dart:convert';

import 'package:delycattessen_flutter/core/network/api_exception.dart';
import 'package:delycattessen_flutter/core/network/base_api_service.dart';
import 'package:delycattessen_flutter/core/session/session_manager.dart';
import 'package:delycattessen_flutter/core/storage/token_storage.dart';
import 'package:delycattessen_flutter/features/auth/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Api extends BaseApiService {
  Future<dynamic> get(String url, {bool requiresAuth = true}) =>
      performGetRequest(url, requiresAuth: requiresAuth);
}

const _url = 'http://127.0.0.1:8000/api/x/';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

const _inactive = {
  'detail': 'Tu cuenta fue desactivada.',
  'code': 'user_inactive',
};

class _Backend {
  _Backend(this.answer);

  /// Answers every request except the token refresh.
  final http.Response Function(http.Request request) answer;
  http.Response Function() refresh = () =>
      _json({'access': 'new-access', 'refresh': 'new-refresh'});
  final paths = <String>[];

  int get refreshes => paths.where((p) => p.endsWith('/token/refresh/')).length;

  Future<http.Response> handle(http.Request request) async {
    paths.add(request.url.path);
    if (request.url.path.endsWith('/token/refresh/')) return refresh();
    return answer(request);
  }
}

Future<_Backend> _setUp(
  WidgetTester tester,
  http.Response Function(http.Request) answer,
) async {
  FlutterSecureStorage.setMockInitialValues({
    'access_token': 'old-access',
    'refresh_token': 'old-refresh',
  });
  final backend = _Backend(answer);
  final original = BaseApiService.httpClient;
  BaseApiService.httpClient = MockClient(backend.handle);
  addTearDown(() => BaseApiService.httpClient = original);
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: SessionManager.navigatorKey,
      home: const Scaffold(body: Text('app home')),
    ),
  );
  return backend;
}

/// Lets the forced-logout flag and the notice timers run out.
Future<void> _finish(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 10));

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  // 176faeb: a deactivated account must end the session and show the login.
  group('BaseApiService with a deactivated account', () {
    testWidgets('logs out and goes to login without trying a refresh', (
      tester,
    ) async {
      final backend = await _setUp(tester, (_) => _json(_inactive, 401));
      final ended = SessionManager.sessionEnded.value;

      await expectLater(
        _Api().get(_url),
        throwsA(
          isA<ApiException>().having((e) => e.isUserInactive, 'inactive', true),
        ),
      );
      await _settle(tester);

      expect(backend.refreshes, 0);
      expect(backend.paths, hasLength(1));
      expect(await TokenStorage.getAccessToken(), isNull);
      expect(await TokenStorage.getRefreshToken(), isNull);
      expect(SessionManager.sessionEnded.value, ended + 1);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Cuenta desactivada'), findsOneWidget);
      expect(find.text('Tu cuenta fue desactivada.'), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('an unauthenticated request does not end a session', (
      tester,
    ) async {
      final backend = await _setUp(
        tester,
        (_) => _json({'detail': 'Credenciales inválidas'}, 401),
      );

      await expectLater(
        _Api().get(_url, requiresAuth: false),
        throwsA(isA<ApiException>()),
      );
      await _settle(tester);

      expect(backend.refreshes, 0);
      expect(await TokenStorage.getAccessToken(), 'old-access');
      expect(find.byType(LoginScreen), findsNothing);
      await _finish(tester);
    });
  });

  group('BaseApiService with an expired access token', () {
    testWidgets('refreshes once and repeats the request', (tester) async {
      var calls = 0;
      final backend = await _setUp(tester, (_) {
        calls++;
        return calls == 1
            ? _json({'detail': 'expired'}, 401)
            : _json({'ok': 1});
      });

      final response = await _Api().get(_url);

      expect(response, {'ok': 1});
      expect(backend.refreshes, 1);
      expect(await TokenStorage.getAccessToken(), 'new-access');
      expect(await TokenStorage.getRefreshToken(), 'new-refresh');
      expect(find.byType(LoginScreen), findsNothing);
      await _finish(tester);
    });

    testWidgets('concurrent requests share a single refresh', (tester) async {
      var calls = 0;
      final backend = await _setUp(tester, (_) {
        calls++;
        return calls <= 2
            ? _json({'detail': 'expired'}, 401)
            : _json({'ok': 1});
      });

      final api = _Api();
      await Future.wait([api.get(_url), api.get('${_url}b/')]);

      expect(backend.refreshes, 1);
      await _finish(tester);
    });

    testWidgets('a rejected refresh ends the session and shows the login', (
      tester,
    ) async {
      final backend = await _setUp(
        tester,
        (_) => _json({'detail': 'expired'}, 401),
      );
      backend.refresh = () => _json({'detail': 'Token inválido'}, 401);

      await expectLater(_Api().get(_url), throwsA(isA<ApiException>()));
      await _settle(tester);

      expect(await TokenStorage.getAccessToken(), isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Sesión finalizada'), findsOneWidget);
      expect(
        find.text('Tu sesión expiró. Inicia sesión de nuevo.'),
        findsOneWidget,
      );
      await _finish(tester);
    });

    testWidgets('a refresh that finds the account deactivated says so', (
      tester,
    ) async {
      final backend = await _setUp(
        tester,
        (_) => _json({'detail': 'expired'}, 401),
      );
      backend.refresh = () => _json(_inactive, 401);

      await expectLater(_Api().get(_url), throwsA(isA<ApiException>()));
      await _settle(tester);

      expect(find.text('Cuenta desactivada'), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('losing the connection while refreshing keeps the session', (
      tester,
    ) async {
      final backend = await _setUp(
        tester,
        (_) => _json({'detail': 'expired'}, 401),
      );
      backend.refresh = () => throw http.ClientException('offline');

      await expectLater(
        _Api().get(_url),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            startsWith('Error de conexión'),
          ),
        ),
      );
      await _settle(tester);

      expect(await TokenStorage.getRefreshToken(), 'old-refresh');
      expect(find.byType(LoginScreen), findsNothing);
      await _finish(tester);
    });

    testWidgets('a server error never ends the session', (tester) async {
      final backend = await _setUp(
        tester,
        (_) => _json({'detail': 'boom'}, 500),
      );

      await expectLater(_Api().get(_url), throwsA(isA<ApiException>()));

      expect(backend.refreshes, 0);
      expect(await TokenStorage.getAccessToken(), 'old-access');
      await _finish(tester);
    });
  });
}
