import 'package:delycattessen_flutter/core/session/session_manager.dart';
import 'package:delycattessen_flutter/core/storage/token_storage.dart';
import 'package:delycattessen_flutter/core/theme/app_theme.dart';
import 'package:delycattessen_flutter/features/auth/screens/login_screen.dart';
import 'package:delycattessen_flutter/features/pos/screens/pos_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _openPos(WidgetTester tester) async {
  FlutterSecureStorage.setMockInitialValues({
    'access_token': 'access',
    'refresh_token': 'refresh',
  });
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: const PosHomeScreen(userName: 'Roberto'),
    ),
  );
  await tester.pump();
}

Future<void> _advance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  // cebc9f0: the POS logs out through AuthService, not by clearing tokens.
  testWidgets('confirming the logout ends the session and shows the login', (
    tester,
  ) async {
    await _openPos(tester);
    final ended = SessionManager.sessionEnded.value;

    await tester.tap(find.byTooltip('Cerrar sesión'));
    await _advance(tester);
    expect(
      find.text('¿Estás seguro de que deseas cerrar sesión en el POS?'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Cerrar sesión'));
    await _advance(tester);

    expect(await TokenStorage.getAccessToken(), isNull);
    expect(await TokenStorage.getRefreshToken(), isNull);
    // Account-bound state (e.g. the children list) listens to this signal.
    expect(SessionManager.sessionEnded.value, ended + 1);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(PosHomeScreen), findsNothing);
  });

  testWidgets('cancelling the logout keeps the session', (tester) async {
    await _openPos(tester);
    final ended = SessionManager.sessionEnded.value;

    await tester.tap(find.byTooltip('Cerrar sesión'));
    await _advance(tester);
    await tester.tap(find.text('Cancelar'));
    await _advance(tester);

    expect(await TokenStorage.getAccessToken(), 'access');
    expect(SessionManager.sessionEnded.value, ended);
    expect(find.byType(PosHomeScreen), findsOneWidget);
  });
}
