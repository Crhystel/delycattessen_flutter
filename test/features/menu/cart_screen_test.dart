import 'dart:convert';

import 'package:delycattessen_flutter/core/network/base_api_service.dart';
import 'package:delycattessen_flutter/core/theme/app_colors.dart';
import 'package:delycattessen_flutter/features/auth/models/auth_models.dart';
import 'package:delycattessen_flutter/features/auth/services/auth_service.dart';
import 'package:delycattessen_flutter/features/children/providers/children_provider.dart';
import 'package:delycattessen_flutter/features/menu/models/menu_models.dart';
import 'package:delycattessen_flutter/features/menu/screens/cart_screen.dart';
import 'package:delycattessen_flutter/features/menu/utils/orders_reload_policy.dart';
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
        id: 5,
        firstName: 'Ana',
        lastName: 'Pérez',
        institutionName: 'Martim Cereré',
        balance: 3,
      ),
    ];
  }
}

final _soup = MenuDish(id: 1, name: 'Sopa', description: '', price: 2.50);
final _juice = MenuDish(id: 2, name: 'Jugo', description: '', price: 1.25);
final _peanuts = MenuDish(
  id: 3,
  name: 'Maní dulce',
  description: '',
  price: 1,
  hasStudentAllergens: true,
);

/// Records the pre-orders posted by the screen.
class _Backend {
  _Backend({this.status = 201, Object? body})
    : body = body ?? {'id': 90, 'status': 'PENDING'};

  final int status;
  final Object body;
  final posted = <Map<String, dynamic>>[];

  Future<http.Response> handle(http.Request request) async {
    if (request.method == 'POST' && request.url.path.endsWith('/preorder/')) {
      posted.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response(jsonEncode(body), status);
    }
    return http.Response('{}', 404);
  }
}

class _Opened {
  _Opened(this.auth, this.backend, this.result);

  final _FakeAuth auth;
  final _Backend backend;
  final ValueNotifier<Object?> result;
}

Future<_Opened> _open(
  WidgetTester tester, {
  Map<int, int> cart = const {1: 2, 2: 1},
  List<MenuDish>? dishes,
  double? balance = 10,
  _Backend? backend,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  final fake = backend ?? _Backend();
  final original = BaseApiService.httpClient;
  BaseApiService.httpClient = MockClient(fake.handle);
  addTearDown(() => BaseApiService.httpClient = original);
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final auth = _FakeAuth();
  final result = ValueNotifier<Object?>(null);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => ChildrenProvider(authService: auth),
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result.value = await Navigator.of(context).push<Object?>(
                  MaterialPageRoute(
                    builder: (_) => CartScreen(
                      studentId: 5,
                      deliveryDate: '2026-11-04',
                      cart: cart,
                      dishes: dishes ?? [_soup, _juice, _peanuts],
                      childName: 'Ana',
                      childBalance: balance,
                    ),
                  ),
                );
              },
              child: const Text('open cart'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open cart'));
  await tester.pumpAndSettle();
  return _Opened(auth, fake, result);
}

Finder get _plus => find.byIcon(Icons.add);
Finder get _minus => find.byIcon(Icons.remove);

void main() {
  group('lines and totals', () {
    testWidgets('lists each dish with its quantity and the total to pay', (
      tester,
    ) async {
      await _open(tester);

      expect(find.text('Mi carrito'), findsOneWidget);
      expect(find.textContaining('Entrega:'), findsOneWidget);
      expect(find.text('Sopa'), findsOneWidget);
      expect(find.text('Jugo'), findsOneWidget);
      // 2 x 2.50 + 1 x 1.25
      expect(find.text('\$6.25'), findsOneWidget);
      expect(find.text('Pagar \$6.25'), findsOneWidget);
      expect(find.text('Método de pago'), findsOneWidget);
      expect(find.text('Billetera Digital'), findsOneWidget);
    });

    testWidgets('flags a balance that does not cover the total', (
      tester,
    ) async {
      await _open(tester, balance: 4);

      expect(find.text('Saldo disponible'), findsOneWidget);
      final balance = tester.widget<Text>(find.text('\$4.00'));
      expect(balance.style!.color, AppColors.danger500);
    });

    testWidgets('does not flag a balance that covers the total', (
      tester,
    ) async {
      await _open(tester, balance: 10);

      final balance = tester.widget<Text>(find.text('\$10.00'));
      expect(balance.style!.color, isNot(AppColors.danger500));
    });

    testWidgets('has no balance row when the balance is unknown', (
      tester,
    ) async {
      await _open(tester, balance: null);

      expect(find.text('Saldo disponible'), findsNothing);
    });

    testWidgets('plus and minus update the quantity and the total', (
      tester,
    ) async {
      await _open(tester);

      await tester.tap(_plus.first);
      await tester.pump();
      expect(find.text('Pagar \$8.75'), findsOneWidget);

      await tester.tap(_minus.first);
      await tester.pump();
      await tester.tap(_minus.first);
      await tester.pump();
      expect(find.text('Pagar \$3.75'), findsOneWidget);
    });

    testWidgets('with several lines a whole dish can be removed', (
      tester,
    ) async {
      await _open(tester);

      await tester.tap(find.byTooltip('Quitar del carrito').first);
      await tester.pump();

      expect(find.text('Sopa'), findsNothing);
      expect(find.text('Pagar \$1.25'), findsOneWidget);
      // One line left: no quick-remove button, the minus becomes the trash.
      expect(find.byTooltip('Quitar del carrito'), findsNothing);
    });

    testWidgets('removing the last dish shows the empty state', (tester) async {
      await _open(tester, cart: const {2: 1});

      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pump();

      expect(find.text('Tu carrito está vacío'), findsOneWidget);
      expect(find.text('Carrito vacío'), findsOneWidget);
      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Carrito vacío'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('a dish that is no longer offered is ignored', (tester) async {
      await _open(tester, cart: const {1: 1, 99: 4});

      expect(find.text('Pagar \$2.50'), findsOneWidget);
    });
  });

  group('allergens', () {
    testWidgets('an unsafe dish blocks the payment and sends nothing', (
      tester,
    ) async {
      final opened = await _open(tester, cart: const {1: 1, 3: 1});

      expect(find.textContaining('Quita estos productos'), findsOneWidget);
      expect(find.text('• Maní dulce'), findsOneWidget);
      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Revisa los alérgenos'),
      );
      expect(button.onPressed, isNull);
      expect(opened.backend.posted, isEmpty);
    });

    testWidgets('removing the unsafe dish enables the payment again', (
      tester,
    ) async {
      await _open(tester, cart: const {1: 1, 3: 1});

      await tester.tap(find.byTooltip('Quitar del carrito').last);
      await tester.pump();

      expect(find.textContaining('Quita estos productos'), findsNothing);
      expect(find.text('Pagar \$2.50'), findsOneWidget);
    });
  });

  group('checkout', () {
    testWidgets('pays: sends the order, refreshes balances and closes', (
      tester,
    ) async {
      final opened = await _open(tester);
      final loadsBefore = opened.auth.loads;
      var reloads = 0;
      OrdersReloadSignal.listenable.addListener(() => reloads++);

      await tester.tap(find.text('Pagar \$6.25'));
      await tester.pumpAndSettle();

      expect(opened.backend.posted.single, {
        'student_id': 5,
        'delivery_date': '2026-11-04',
        'items': [
          {'dish_id': 1, 'quantity': 2},
          {'dish_id': 2, 'quantity': 1},
        ],
      });
      expect(reloads, 1);
      expect(opened.auth.loads, greaterThan(loadsBefore));
      expect(find.text('Mi carrito'), findsNothing);
      expect(opened.result.value, isTrue);
      expect(find.text('¡Pago Exitoso!'), findsOneWidget);
      expect(
        find.text('Tu pedido ha sido registrado (-\$6.25)'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('a rejected order shows the reason and stays open', (
      tester,
    ) async {
      final opened = await _open(
        tester,
        backend: _Backend(status: 400, body: {'detail': 'Saldo insuficiente'}),
      );

      await tester.tap(find.text('Pagar \$6.25'));
      await tester.pumpAndSettle();

      expect(opened.backend.posted, hasLength(1));
      expect(find.text('No se pudo procesar el pedido'), findsOneWidget);
      expect(find.text('Saldo insuficiente'), findsOneWidget);
      expect(find.text('Mi carrito'), findsOneWidget);
      expect(opened.result.value, isNull);
      // The spinner is gone and the button can be used again.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Pagar \$6.25'),
      );
      expect(button.onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('going back', () {
    testWidgets('the arrow returns the edited cart to the menu', (
      tester,
    ) async {
      final opened = await _open(tester);

      await tester.tap(_plus.first);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(opened.result.value, {1: 3, 2: 1});
    });

    testWidgets('the system back button returns the cart too', (tester) async {
      final opened = await _open(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(opened.result.value, {1: 2, 2: 1});
    });
  });
}
