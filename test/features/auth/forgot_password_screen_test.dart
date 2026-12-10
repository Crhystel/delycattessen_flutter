import 'dart:convert';

import 'package:delycattessen_flutter/core/network/base_api_service.dart';
import 'package:delycattessen_flutter/core/theme/app_theme.dart';
import 'package:delycattessen_flutter/features/auth/screens/forgot_password_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Backend {
  int codeStatus = 200;
  int confirmStatus = 200;
  final codeRequests = <Map<String, dynamic>>[];
  final confirmRequests = <Map<String, dynamic>>[];

  Future<http.Response> handle(http.Request request) async {
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    if (request.url.path.endsWith('/password-reset/request/')) {
      codeRequests.add(body);
      return http.Response(
        jsonEncode(
          codeStatus == 200
              ? {'message': 'ok'}
              : {'detail': 'No existe una cuenta con ese correo.'},
        ),
        codeStatus,
      );
    }
    if (request.url.path.endsWith('/password-reset/confirm/')) {
      confirmRequests.add(body);
      return http.Response(
        jsonEncode(
          confirmStatus == 200
              ? {'message': 'ok'}
              : {'detail': 'El código no es válido o venció.'},
        ),
        confirmStatus,
      );
    }
    return http.Response('{}', 404);
  }
}

Future<_Backend> _open(WidgetTester tester) async {
  FlutterSecureStorage.setMockInitialValues({});
  final backend = _Backend();
  final original = BaseApiService.httpClient;
  BaseApiService.httpClient = MockClient(backend.handle);
  addTearDown(() => BaseApiService.httpClient = original);
  await tester.binding.setSurfaceSize(const Size(900, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await _advance(tester);
  return backend;
}

/// The bubbles animate forever, so pumpAndSettle would never settle.
Future<void> _advance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _drain(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 10));

Finder _field(String hint) => find.widgetWithText(TextField, hint);

Future<void> _tap(WidgetTester tester, String label) async {
  // A previous notice can cover the button.
  await _drain(tester);
  await tester.tap(find.text(label));
  await _advance(tester);
}

Future<void> _requestCode(
  WidgetTester tester, {
  String email = 'a@b.com',
}) async {
  await tester.enterText(_field('Correo electrónico'), email);
  await _tap(tester, 'Enviar código');
}

Future<void> _fillReset(
  WidgetTester tester, {
  String code = '123456',
  String password = 'Abcdef1!',
  String? confirm,
}) async {
  await tester.enterText(_field('Código de 6 dígitos'), code);
  await tester.enterText(_field('Nueva contraseña'), password);
  await tester.enterText(
    _field('Confirmar nueva contraseña'),
    confirm ?? password,
  );
  await _tap(tester, 'Restablecer contraseña');
}

void main() {
  group('request the code', () {
    testWidgets('an email without @ is not sent', (tester) async {
      final backend = await _open(tester);

      await _requestCode(tester, email: 'sin-arroba');

      expect(find.text('Correo requerido'), findsOneWidget);
      expect(backend.codeRequests, isEmpty);
      expect(find.text('Enviar código'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('sends the trimmed lowercase email and moves on', (
      tester,
    ) async {
      final backend = await _open(tester);

      await _requestCode(tester, email: '  Padre@Mail.COM ');

      expect(backend.codeRequests.single, {'email': 'padre@mail.com'});
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(find.textContaining('padre@mail.com'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('a rejected email shows the reason and stays', (tester) async {
      final backend = await _open(tester);
      backend.codeStatus = 400;

      await _requestCode(tester);

      expect(find.text('No se pudo enviar el código'), findsOneWidget);
      expect(find.text('No existe una cuenta con ese correo.'), findsOneWidget);
      expect(find.text('Recuperar contraseña'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('mentions that students ask their representative', (
      tester,
    ) async {
      await _open(tester);

      expect(find.textContaining('Si eres estudiante'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('the back link closes the screen', (tester) async {
      await _open(tester);

      await _tap(tester, 'Volver al inicio de sesión');

      expect(find.byType(ForgotPasswordScreen), findsNothing);
    });
  });

  group('set the new password', () {
    Future<_Backend> atCodeStep(WidgetTester tester) async {
      final backend = await _open(tester);
      await _requestCode(tester, email: 'padre@mail.com');
      return backend;
    }

    testWidgets('the code accepts only 6 digits', (tester) async {
      await atCodeStep(tester);

      await tester.enterText(_field('Código de 6 dígitos'), '12a4-5678');

      final field = tester.widget<TextField>(_field('Código de 6 dígitos'));
      expect(field.controller!.text, '124567');
      await _drain(tester);
    });

    testWidgets('an incomplete code is not sent', (tester) async {
      final backend = await atCodeStep(tester);

      await _fillReset(tester, code: '123');

      expect(find.text('Código incompleto'), findsOneWidget);
      expect(backend.confirmRequests, isEmpty);
      await _drain(tester);
    });

    testWidgets('a weak password is not sent', (tester) async {
      final backend = await atCodeStep(tester);

      await _fillReset(tester, password: 'abc');

      expect(find.text('Contraseña insegura'), findsOneWidget);
      expect(backend.confirmRequests, isEmpty);
      await _drain(tester);
    });

    testWidgets('a different confirmation is not sent', (tester) async {
      final backend = await atCodeStep(tester);

      await _fillReset(tester, confirm: 'Abcdef1?');

      expect(find.text('Las contraseñas no coinciden'), findsWidgets);
      expect(backend.confirmRequests, isEmpty);
      await _drain(tester);
    });

    testWidgets('a valid reset sends everything and confirms it', (
      tester,
    ) async {
      final backend = await atCodeStep(tester);

      await _fillReset(tester);

      expect(backend.confirmRequests.single, {
        'email': 'padre@mail.com',
        'code': '123456',
        'new_password': 'Abcdef1!',
        'confirm_password': 'Abcdef1!',
      });
      expect(find.text('Contraseña actualizada'), findsOneWidget);

      await _tap(tester, 'Ir a iniciar sesión');
      expect(find.byType(ForgotPasswordScreen), findsNothing);
    });

    testWidgets('a wrong or expired code shows the reason and stays', (
      tester,
    ) async {
      final backend = await atCodeStep(tester);
      backend.confirmStatus = 400;

      await _fillReset(tester);

      expect(find.text('No se pudo restablecer la contraseña'), findsOneWidget);
      expect(find.text('El código no es válido o venció.'), findsOneWidget);
      expect(find.text('Revisa tu correo'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('resending asks for a new code and clears the old one', (
      tester,
    ) async {
      final backend = await atCodeStep(tester);
      await tester.enterText(_field('Código de 6 dígitos'), '111111');

      await _tap(tester, '¿No te llegó? Reenviar código');

      expect(backend.codeRequests, hasLength(2));
      expect(find.text('Código reenviado'), findsOneWidget);
      final field = tester.widget<TextField>(_field('Código de 6 dígitos'));
      expect(field.controller!.text, isEmpty);
      await _drain(tester);
    });

    testWidgets('going back returns to the email and clears the form', (
      tester,
    ) async {
      await atCodeStep(tester);
      await tester.enterText(_field('Código de 6 dígitos'), '123456');
      await tester.enterText(_field('Nueva contraseña'), 'Abcdef1!');

      await tester.tap(find.byIcon(Icons.arrow_back));
      await _advance(tester);
      expect(find.text('Recuperar contraseña'), findsOneWidget);

      // Forward again: the previous code and password are gone.
      await _tap(tester, 'Enviar código');
      final code = tester.widget<TextField>(_field('Código de 6 dígitos'));
      final password = tester.widget<TextField>(_field('Nueva contraseña'));
      expect(code.controller!.text, isEmpty);
      expect(password.controller!.text, isEmpty);
      await _drain(tester);
    });
  });
}
