import 'dart:convert';

import 'package:delycattessen_flutter/core/network/base_api_service.dart';
import 'package:delycattessen_flutter/core/session/session_manager.dart';
import 'package:delycattessen_flutter/core/storage/token_storage.dart';
import 'package:delycattessen_flutter/features/auth/models/auth_models.dart';
import 'package:delycattessen_flutter/features/auth/screens/auth_gate_screen.dart';
import 'package:delycattessen_flutter/features/auth/screens/change_password_screen.dart';
import 'package:delycattessen_flutter/features/auth/screens/login_screen.dart';
import 'package:delycattessen_flutter/features/auth/screens/student_registration_screen.dart';
import 'package:delycattessen_flutter/features/children/providers/children_provider.dart';
import 'package:delycattessen_flutter/features/children/screens/parent_shell.dart';
import 'package:delycattessen_flutter/features/pos/screens/pos_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

/// Fake backend: [me] answers /users/me/ and [refresh] the token refresh.
class _Backend {
  _Backend({this.me = const {}, this.refresh});

  Map<String, dynamic> me;
  http.Response Function()? refresh;
  final paths = <String>[];

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    paths.add(path);
    if (path.endsWith('/token/refresh/')) {
      return refresh?.call() ??
          _json({'access': 'fresh-access', 'refresh': 'fresh-refresh'});
    }
    if (path.endsWith('/users/me/')) {
      return _json({'id': 1, 'first_name': 'Roberto', ...me});
    }
    if (path.endsWith('/change-password/')) {
      return _json({
        'message': 'ok',
        'access': 'changed-access',
        'refresh': 'changed-refresh',
      });
    }
    if (path.endsWith('/users/children/')) return _json(<Object>[]);
    if (path.endsWith('/users/institutions/')) {
      return _json([
        {'id': 1, 'name': 'Sauce'},
      ]);
    }
    return _json({'detail': 'not found'}, 404);
  }
}

_Backend _install(
  WidgetTester tester, {
  _Backend? backend,
  bool tokens = true,
}) {
  FlutterSecureStorage.setMockInitialValues({
    if (tokens) 'access_token': 'old-access',
    if (tokens) 'refresh_token': 'old-refresh',
  });
  final fake = backend ?? _Backend();
  final original = BaseApiService.httpClient;
  BaseApiService.httpClient = MockClient(fake.handle);
  addTearDown(() => BaseApiService.httpClient = original);
  return fake;
}

Future<void> _pumpApp(WidgetTester tester, Widget home) async {
  await tester.binding.setSurfaceSize(const Size(900, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => ChildrenProvider(),
      child: MaterialApp(navigatorKey: SessionManager.navigatorKey, home: home),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// The bubbles animate forever, so pumpAndSettle would never settle.
Future<void> _advance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _drain(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 10));

void main() {
  group('AuthGateScreen', () {
    // 176faeb: the app start also ends a session of a deactivated account.
    testWidgets('a deactivated account goes to login with the notice', (
      tester,
    ) async {
      _install(
        tester,
        backend: _Backend(
          refresh: () => _json({
            'detail': 'Tu cuenta fue desactivada.',
            'code': 'user_inactive',
          }, 401),
        ),
      );

      await _pumpApp(tester, const AuthGateScreen());

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Cuenta desactivada'), findsOneWidget);
      expect(await TokenStorage.getRefreshToken(), isNull);
      await _drain(tester);
    });

    testWidgets('a rejected refresh goes to login', (tester) async {
      _install(
        tester,
        backend: _Backend(refresh: () => _json({'detail': 'invalid'}, 401)),
      );

      await _pumpApp(tester, const AuthGateScreen());

      expect(find.byType(LoginScreen), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('without a stored session it goes to login', (tester) async {
      final backend = _install(tester, tokens: false);

      await _pumpApp(tester, const AuthGateScreen());

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(backend.paths, isEmpty);
      await _drain(tester);
    });

    // e4022d4: the cashier lands on the POS, not on the parent screens.
    testWidgets('operations staff opens the POS home', (tester) async {
      _install(tester, backend: _Backend(me: {'role': 'OPERATIONS_STAFF'}));

      await _pumpApp(tester, const AuthGateScreen());

      expect(find.byType(PosHomeScreen), findsOneWidget);
      expect(find.text('¡Hola, Roberto!'), findsOneWidget);
      await _drain(tester);
    });

    // ff38dec: a temporary password must be changed before using the app.
    testWidgets('a temporary password goes to the forced change', (
      tester,
    ) async {
      _install(
        tester,
        backend: _Backend(
          me: {'role': 'OPERATIONS_STAFF', 'must_change_password': true},
        ),
      );

      await _pumpApp(tester, const AuthGateScreen());

      expect(find.byType(ChangePasswordScreen), findsOneWidget);
      expect(find.byType(PosHomeScreen), findsNothing);
      await _drain(tester);
    });

    testWidgets('a parent without children is sent to register the first', (
      tester,
    ) async {
      _install(
        tester,
        backend: _Backend(me: {'role': 'PARENT', 'has_children': false}),
      );

      await _pumpApp(tester, const AuthGateScreen());

      expect(find.byType(StudentRegistrationScreen), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('a parent with children opens the parent shell', (
      tester,
    ) async {
      _install(
        tester,
        backend: _Backend(me: {'role': 'PARENT', 'has_children': true}),
      );

      await _pumpApp(tester, const AuthGateScreen());

      expect(find.byType(ParentShell), findsOneWidget);
      await _drain(tester);
    });
  });

  // ff38dec: forced password change screen.
  group('ChangePasswordScreen', () {
    final me = MeResponse(
      id: 1,
      email: 'caja@mail.com',
      firstName: 'Roberto',
      lastName: 'Mora',
      role: 'OPERATIONS_STAFF',
      hasChildren: false,
      hasPaymentPin: false,
      mustChangePassword: true,
    );

    Future<void> open(WidgetTester tester) async {
      await _pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ChangePasswordScreen(
                    me: me,
                    usernameFallback: 'caja@mail.com',
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _advance(tester);
    }

    Future<void> fill(
      WidgetTester tester, {
      String current = 'Temp-123',
      String password = 'Abcdef1!',
      String? confirm,
    }) async {
      await tester.enterText(
        find.widgetWithText(TextField, 'Contraseña temporal'),
        current,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Nueva contraseña'),
        password,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Confirmar nueva contraseña'),
        confirm ?? password,
      );
      await tester.tap(find.text('Guardar y continuar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('cannot be skipped: no back arrow and the route stays', (
      tester,
    ) async {
      _install(tester);
      await open(tester);

      expect(find.byIcon(Icons.arrow_back), findsNothing);
      // The Android back button.
      await tester.binding.handlePopRoute();
      await _advance(tester);

      expect(find.byType(ChangePasswordScreen), findsOneWidget);
    });

    testWidgets('an empty current password is not sent', (tester) async {
      final backend = _install(tester);
      await open(tester);

      await fill(tester, current: '');

      expect(find.text('Datos incompletos'), findsOneWidget);
      expect(
        backend.paths.where((p) => p.endsWith('/change-password/')),
        isEmpty,
      );
      await _drain(tester);
    });

    testWidgets('a weak password is not sent', (tester) async {
      final backend = _install(tester);
      await open(tester);

      await fill(tester, password: 'abc');

      expect(find.text('Contraseña insegura'), findsOneWidget);
      expect(
        backend.paths.where((p) => p.endsWith('/change-password/')),
        isEmpty,
      );
      await _drain(tester);
    });

    testWidgets('different confirmation is not sent', (tester) async {
      final backend = _install(tester);
      await open(tester);

      await fill(tester, confirm: 'Abcdef1?');

      expect(find.text('Las contraseñas no coinciden'), findsWidgets);
      expect(
        backend.paths.where((p) => p.endsWith('/change-password/')),
        isEmpty,
      );
      await _drain(tester);
    });

    testWidgets('a valid change keeps the new tokens and enters the app', (
      tester,
    ) async {
      _install(tester);
      await open(tester);

      await fill(tester);
      await tester.pump(const Duration(milliseconds: 600));

      expect(await TokenStorage.getAccessToken(), 'changed-access');
      expect(find.byType(PosHomeScreen), findsOneWidget);
      expect(find.byType(ChangePasswordScreen), findsNothing);
      await _drain(tester);
    });
  });

  // e4022d4: the back arrow of the student registration.
  group('StudentRegistrationScreen back button', () {
    testWidgets('closes the screen when it was pushed on top of another', (
      tester,
    ) async {
      _install(tester);
      await _pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const StudentRegistrationScreen(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _advance(tester);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await _advance(tester);

      expect(find.byType(StudentRegistrationScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('goes to login when it is the first screen of the stack', (
      tester,
    ) async {
      _install(tester);
      await _pumpApp(tester, const StudentRegistrationScreen());

      await tester.tap(find.byIcon(Icons.arrow_back));
      await _advance(tester);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(StudentRegistrationScreen), findsNothing);
    });
  });
}
