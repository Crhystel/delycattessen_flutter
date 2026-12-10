import 'package:delycattessen_flutter/core/network/base_api_service.dart';
import 'package:delycattessen_flutter/features/auth/models/auth_models.dart';
import 'package:delycattessen_flutter/features/auth/screens/forgot_password_screen.dart';
import 'package:delycattessen_flutter/features/auth/screens/login_screen.dart';
import 'package:delycattessen_flutter/features/auth/screens/student_registration_screen.dart';
import 'package:delycattessen_flutter/features/auth/services/auth_service.dart';
import 'package:delycattessen_flutter/features/children/providers/children_provider.dart';
import 'package:delycattessen_flutter/features/children/screens/children_list_screen.dart';
import 'package:delycattessen_flutter/features/children/screens/parent_shell.dart';
import 'package:delycattessen_flutter/features/contingency/screens/member_home_screen.dart';
import 'package:delycattessen_flutter/features/menu/models/menu_models.dart';
import 'package:delycattessen_flutter/features/menu/screens/cart_screen.dart';
import 'package:delycattessen_flutter/features/menu/screens/orders_screen.dart';
import 'package:delycattessen_flutter/features/menu/services/menu_service.dart';
import 'package:delycattessen_flutter/features/pos/models/pos_identification_model.dart';
import 'package:delycattessen_flutter/features/pos/providers/pos_cart_controller.dart';
import 'package:delycattessen_flutter/features/pos/screens/pos_checkout_screen.dart';
import 'package:delycattessen_flutter/features/pos/screens/pos_home_screen.dart';
import 'package:delycattessen_flutter/features/pos/widgets/identified_user_sheet.dart';
import 'package:delycattessen_flutter/features/wallet/screens/pin_entry_screen.dart';
import 'package:delycattessen_flutter/features/wallet/screens/wallet_recharge_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import '../../support/device_matrix.dart';

// RNF-02: every key screen renders on every device size and text scale with
// no overflow or other framework error. Screens already covered by
// layout_overflow_test.dart and parent_screens_overflow_test.dart (profile,
// profile forms, allergies, child menu) are not repeated here.

const _longName = 'Maria Fernanda Alexandra Villavicencio Zambrano';
const _school = 'Unidad Educativa Particular Bilingue Martim Cerere Norte';

Child _child(int id, String name, double balance) => Child(
  id: id,
  firstName: name,
  lastName: 'Villavicencio Zambrano',
  institutionName: _school,
  balance: balance,
  walletId: id,
);

class _FakeAuth extends AuthService {
  @override
  Future<List<Child>> getChildren() async => [
    _child(1, _longName, 1.5),
    _child(2, 'Luis', 25),
  ];

  @override
  Future<MeResponse> getMe() async => MeResponse(
    id: 1,
    email: 'padre@mail.com',
    firstName: 'Marta',
    lastName: 'Villavicencio',
    role: 'PARENT',
    hasChildren: true,
    hasPaymentPin: true,
    mustChangePassword: false,
  );
}

class _FakeMenu extends MenuService {
  @override
  Future<List<MenuDay>> getStudentMonthlyMenu(int studentId) async => [
    MenuDay(
      id: 1,
      date: DateTime.now()
          .add(const Duration(days: 1))
          .toIso8601String()
          .substring(0, 10),
      isBlockedByParentalControl: false,
      dishes: [
        MenuDish(
          id: 1,
          name: 'Seco de pollo con arroz y ensalada fresca de la casa',
          description: 'Rico',
          price: 3.5,
        ),
      ],
    ),
  ];

  @override
  Future<CatalogOffers> getActiveOffers({int? studentId}) async =>
      CatalogOffers(
        combos: [
          Combo(
            id: 3,
            name: 'Combo almuerzo completo con postre y bebida',
            price: 3.5,
            regularPrice: 4.5,
            endDate: DateTime.now().add(const Duration(days: 30)),
            items: const [
              ComboItem(productId: 1, name: 'Sánduche', quantity: 1),
              ComboItem(productId: 2, name: 'Cola', quantity: 2),
            ],
          ),
        ],
      );

  @override
  Future<List<PreOrderSummary>> getPreOrders({int? studentId}) async => [];

  @override
  Future<List<OrderEntry>> getPurchases({int? studentId}) async => [
    OrderEntry(
      id: 1,
      studentId: 1,
      studentName: _longName,
      createdAt: DateTime(2026, 11, 3, 12),
      status: PreOrderStatus.pending,
      statusDisplay: 'Pendiente',
      deliveryDate: '2026-11-10',
      totalAmount: 7.5,
      items: [
        PreOrderItemDetail(
          id: 1,
          dishId: 1,
          dishName: 'Seco de pollo con arroz y ensalada fresca de la casa',
          quantity: 2,
          priceAtPurchase: 3.5,
        ),
      ],
      origin: OrderOrigin.preorder,
    ),
    OrderEntry(
      id: 2,
      studentId: 2,
      studentName: 'Luis',
      createdAt: DateTime(2026, 11, 2, 9),
      status: PreOrderStatus.delivered,
      statusDisplay: 'Entregado',
      deliveryDate: '',
      totalAmount: 1.25,
      items: [
        PreOrderItemDetail(
          id: 2,
          dishId: 2,
          dishName: 'Jugo',
          quantity: 1,
          priceAtPurchase: 1.25,
        ),
      ],
      origin: OrderOrigin.pointOfSale,
    ),
  ];
}

Widget _withChildren(Widget screen) {
  final provider = ChildrenProvider(authService: _FakeAuth())..ensureLoaded();
  return ChangeNotifierProvider.value(value: provider, child: screen);
}

final _dishes = [
  MenuDish(
    id: 1,
    name: 'Seco de pollo con arroz y ensalada fresca de la casa',
    description: '',
    price: 3.5,
  ),
  MenuDish(id: 2, name: 'Jugo de naranja', description: '', price: 1.25),
  MenuDish(
    id: 3,
    name: 'Maní dulce',
    description: '',
    price: 1,
    hasStudentAllergens: true,
  ),
];

IdentifiedUser _identified({bool teacher = false}) => IdentifiedUser(
  userId: 1,
  username: 'maria',
  fullName: _longName,
  role: teacher ? 'TEACHER' : 'STUDENT',
  roleDisplay: teacher ? 'Docente' : 'Estudiante',
  institution: _school,
  balance: 1234.5,
  creditAccumulated: teacher ? 98.75 : null,
  allergies: const ['Maní', 'Gluten', 'Soya', 'Huevo', 'Lácteos', 'Sulfitos'],
  pendingOrders: [
    PendingPreOrder(
      preOrderId: 1,
      totalAmount: 7,
      createdAt: '2026-11-03',
      deliveryDate: '2026-11-04',
      items: [
        PendingPreOrderItem(
          dishName: 'Seco de pollo con arroz y ensalada fresca de la casa',
          quantity: 2,
          priceAtPurchase: 3.5,
        ),
      ],
    ),
  ],
  identificationMethod: 'FACE_RECOGNITION',
);

MenuItem _product(int id, String name, double price) => MenuItem(
  id: id,
  name: name,
  description: '',
  price: price,
  category: 'Snacks',
  ingredients: const [],
  allergens: const [],
  stock: 20,
);

PosCartController _cart() {
  final items = [
    _product(1, 'Sánduche de jamón y queso con tomate y lechuga', 2.5),
    _product(2, 'Cola', 1.5),
  ];
  return PosCartController()
    ..setCatalog(items)
    ..addProduct(items[0], 3)
    ..addProduct(items[1], 2);
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  if (finder.evaluate().isEmpty) return;
  await tester.ensureVisible(finder.first);
  await tester.pump();
  await tester.tap(finder.first, warnIfMissed: false);
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  late http.Client originalClient;

  setUpAll(() {
    originalClient = BaseApiService.httpClient;
    // Screens load their data through real services: a QR token for the
    // member home and "nothing found" for anything else.
    BaseApiService.httpClient = MockClient((request) async {
      if (request.url.path.contains('qr')) {
        return http.Response(
          '{"token":"abc123","expires_in":300,"issued_at":"",'
          '"user_id":1,"full_name":"$_longName","balance":"12.50",'
          '"role":"STUDENT"}',
          200,
        );
      }
      if (request.url.path.endsWith('/users/institutions/')) {
        return http.Response('[{"id":1,"name":"$_school"}]', 200);
      }
      if (request.url.path.endsWith('/users/children/')) {
        return http.Response('[]', 200);
      }
      return http.Response('{"detail":"n/a"}', 404);
    });
  });

  tearDownAll(() => BaseApiService.httpClient = originalClient);

  Future<void> storage() async => FlutterSecureStorage.setMockInitialValues({});

  group('parent', () {
    deviceMatrixTest(
      'home (children list) with a combo and low balance',
      () => _withChildren(
        ChildrenListScreen(userName: _longName, menuService: _FakeMenu()),
      ),
      setUp: storage,
      verify: (_) => expect(find.byType(ChildrenListScreen), findsOneWidget),
    );

    deviceMatrixTest(
      'shell with bottom navigation',
      () => _withChildren(ParentShell(authService: _FakeAuth())),
      setUp: storage,
      textScales: matrixLightTextScales,
      verify: (_) => expect(find.text('Inicio'), findsOneWidget),
    );

    deviceMatrixTest(
      'wallet recharge',
      () => _withChildren(const WalletRechargeScreen()),
      setUp: storage,
      textScales: matrixLightTextScales,
      verify: (_) => expect(find.text('Billetera'), findsOneWidget),
    );

    deviceMatrixTest(
      'wallet movements',
      () => _withChildren(
        const WalletRechargeScreen(initialSection: WalletSection.movements),
      ),
      setUp: storage,
      textScales: matrixLightTextScales,
    );

    deviceMatrixTest(
      'cart with an unsafe dish',
      () => _withChildren(
        CartScreen(
          studentId: 1,
          deliveryDate: '2026-11-04',
          cart: const {1: 2, 2: 1, 3: 1},
          dishes: _dishes,
          childName: _longName,
          childBalance: 1.5,
        ),
      ),
      setUp: storage,
      verify: (_) => expect(find.text('Mi carrito'), findsOneWidget),
    );

    deviceMatrixTest(
      'empty cart',
      () => _withChildren(
        CartScreen(
          studentId: 1,
          deliveryDate: '',
          cart: const {},
          dishes: _dishes,
        ),
      ),
      setUp: storage,
      textScales: matrixLightTextScales,
    );

    deviceMatrixTest(
      'orders',
      () =>
          _withChildren(OrdersScreen(embedded: true, menuService: _FakeMenu())),
      setUp: storage,
      textScales: matrixLightTextScales,
      verify: (_) => expect(find.byType(OrdersScreen), findsOneWidget),
    );

    deviceMatrixTest(
      'forgot password: email step',
      () => const ForgotPasswordScreen(),
      setUp: storage,
      verify: (_) => expect(find.text('Enviar código'), findsOneWidget),
    );

    deviceMatrixTest(
      'payment PIN: create',
      () => PinEntryScreen(isCreating: true, onCreate: (_) async {}),
      setUp: storage,
      verify: (_) => expect(find.text('Confirmar'), findsOneWidget),
    );

    deviceMatrixTest(
      'login',
      () => const LoginScreen(),
      setUp: storage,
      textScales: matrixLightTextScales,
      verify: (_) => expect(find.byType(LoginScreen), findsOneWidget),
    );

    deviceMatrixTest(
      'register the first child',
      () => const StudentRegistrationScreen(),
      setUp: storage,
      textScales: matrixLightTextScales,
      verify: (_) => expect(find.text('Siguiente'), findsOneWidget),
    );
  });

  group('student and teacher', () {
    deviceMatrixTest(
      'student home with the QR',
      () => const MemberHomeScreen(initialUserName: _longName),
      setUp: storage,
      textScales: matrixLightTextScales,
      verify: (_) => expect(find.byType(MemberHomeScreen), findsOneWidget),
    );

    deviceMatrixTest(
      'teacher home with the QR',
      () => const MemberHomeScreen(initialUserName: _longName, isTeacher: true),
      setUp: storage,
      textScales: matrixLightTextScales,
    );
  });

  group('POS cashier', () {
    deviceMatrixTest(
      'home',
      () => const PosHomeScreen(userName: _longName),
      setUp: storage,
      textScales: matrixLightTextScales,
      verify: (_) => expect(find.text('Venta rápida'), findsOneWidget),
    );

    deviceMatrixTest(
      'identification result (student)',
      () => Material(child: IdentifiedUserSheet(user: _identified())),
      setUp: storage,
      interact: (tester) async {
        await _tapText(tester, 'Ver todas las alergias');
        await _tapText(tester, 'Ver detalles');
      },
      verify: (_) => expect(find.text('Ver productos  →'), findsOneWidget),
    );

    deviceMatrixTest(
      'identification result (teacher)',
      () => Material(
        child: IdentifiedUserSheet(user: _identified(teacher: true)),
      ),
      setUp: storage,
      textScales: matrixLightTextScales,
    );

    deviceMatrixTest(
      'checkout with an identified customer',
      () => PosCheckoutScreen(cart: _cart(), user: _identified()),
      setUp: storage,
      verify: (_) => expect(find.textContaining('Cobrar'), findsWidgets),
    );

    deviceMatrixTest(
      'quick-sale checkout',
      () => PosCheckoutScreen(cart: _cart()),
      setUp: storage,
      textScales: matrixLightTextScales,
    );
  });
}
