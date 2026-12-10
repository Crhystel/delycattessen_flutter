import 'dart:convert';

import 'package:delycattessen_flutter/core/network/base_api_service.dart';
import 'package:delycattessen_flutter/features/auth/models/auth_models.dart';
import 'package:delycattessen_flutter/features/auth/services/auth_service.dart';
import 'package:delycattessen_flutter/features/children/providers/children_provider.dart';
import 'package:delycattessen_flutter/features/wallet/models/recharge_gateway.dart';
import 'package:delycattessen_flutter/features/wallet/screens/pin_entry_screen.dart';
import 'package:delycattessen_flutter/features/wallet/screens/wallet_recharge_screen.dart';
import 'package:delycattessen_flutter/features/wallet/utils/recharge_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _FakeAuth extends AuthService {
  int loads = 0;

  @override
  Future<List<Child>> getChildren() async {
    loads++;
    return [
      Child(
        id: 3,
        firstName: 'Julieta',
        lastName: 'Venegas',
        institutionName: 'Martin Cerere',
        balance: 9,
        walletId: 1,
      ),
    ];
  }
}

class _FakeLauncher implements RechargeLauncher {
  _FakeLauncher({required this.credited});

  final bool credited;
  RechargeRequestData? started;

  @override
  Future<bool> start(BuildContext context, RechargeRequestData data) async {
    started = data;
    return credited;
  }
}

http.Response _json(Object body) => http.Response(jsonEncode(body), 200);

/// Backend that accepts the payment PIN 1234 and picks Kushki.
http.Response _backend(http.Request request) {
  final path = request.url.path;
  if (path.endsWith('/users/me/')) {
    return _json({
      'id': 1,
      'role': 'PARENT',
      'has_children': true,
      'has_payment_pin': true,
    });
  }
  if (path.endsWith('/verify-payment-pin/')) {
    final pin = (jsonDecode(request.body) as Map)['pin'];
    return _json({'valid': pin == '1234'});
  }
  if (path.endsWith('/recharge/gateway/')) return _json({'gateway': 'kushki'});
  return http.Response('{}', 404);
}

Future<_FakeAuth> _open(WidgetTester tester, _FakeLauncher launcher) async {
  final original = BaseApiService.httpClient;
  BaseApiService.httpClient = MockClient((r) async => _backend(r));
  addTearDown(() => BaseApiService.httpClient = original);
  RechargeLaunchers.register(RechargeGateway.kushki, launcher);
  addTearDown(
    () => RechargeLaunchers.register(
      RechargeGateway.kushki,
      KushkiRechargeLauncher(),
    ),
  );
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final auth = _FakeAuth();
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => ChildrenProvider(authService: auth),
      child: const MaterialApp(home: WalletRechargeScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _rechargeTenDollars(WidgetTester tester) async {
  await tester.tap(find.text('\$10'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Recargar \$10.00 a Julieta'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), '1234');
  await tester.tap(find.text('Confirmar'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  // 41827f1: the success notice only appears when the balance was credited.
  testWidgets('a credited recharge shows the success notice and refreshes', (
    tester,
  ) async {
    final launcher = _FakeLauncher(credited: true);
    final auth = await _open(tester, launcher);
    final loadsBefore = auth.loads;

    await _rechargeTenDollars(tester);

    expect(launcher.started!.walletId, 1);
    expect(launcher.started!.amount, 10);
    expect(find.text('¡Recarga exitosa!'), findsOneWidget);
    expect(
      find.text('Tu recarga de \$10.00 se acreditó correctamente.'),
      findsOneWidget,
    );
    // Balances are asked again and the amount is cleared; the tab stays open.
    expect(auth.loads, greaterThan(loadsBefore));
    expect(find.byType(WalletRechargeScreen), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a recharge that is not credited shows no success notice', (
    tester,
  ) async {
    final launcher = _FakeLauncher(credited: false);
    final auth = await _open(tester, launcher);
    final loadsBefore = auth.loads;

    await _rechargeTenDollars(tester);

    expect(launcher.started, isNotNull);
    expect(find.text('¡Recarga exitosa!'), findsNothing);
    expect(auth.loads, loadsBefore);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a wrong PIN stops the recharge before any gateway', (
    tester,
  ) async {
    final launcher = _FakeLauncher(credited: true);
    await _open(tester, launcher);

    await tester.tap(find.text('\$10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recargar \$10.00 a Julieta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0000');
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    expect(find.text('PIN incorrecto.'), findsOneWidget);
    expect(find.byType(PinEntryScreen), findsOneWidget);
    expect(launcher.started, isNull);
    expect(find.text('¡Recarga exitosa!'), findsNothing);
  });
}
