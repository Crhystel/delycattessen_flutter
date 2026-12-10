import 'package:delycattessen_flutter/core/network/base_api_service.dart';
import 'package:delycattessen_flutter/core/theme/app_theme.dart';
import 'package:delycattessen_flutter/core/widgets/profile_bubble.dart';
import 'package:delycattessen_flutter/features/auth/models/auth_models.dart';
import 'package:delycattessen_flutter/features/auth/screens/login_screen.dart';
import 'package:delycattessen_flutter/features/auth/screens/profile_screen.dart';
import 'package:delycattessen_flutter/features/auth/services/auth_service.dart';
import 'package:delycattessen_flutter/features/children/providers/children_provider.dart';
import 'package:delycattessen_flutter/features/children/screens/children_list_screen.dart';
import 'package:delycattessen_flutter/features/children/screens/parent_shell.dart';
import 'package:delycattessen_flutter/features/children/utils/parent_navigation.dart';
import 'package:delycattessen_flutter/features/children/widgets/custom_bottom_nav.dart';
import 'package:delycattessen_flutter/features/menu/screens/orders_screen.dart';
import 'package:delycattessen_flutter/features/menu/screens/parent_menu_tab.dart';
import 'package:delycattessen_flutter/features/wallet/screens/wallet_recharge_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

Child _child(int id, String name) => Child(
  id: id,
  firstName: name,
  lastName: 'Pérez',
  institutionName: 'Martim Cereré',
  balance: 8,
  walletId: id,
);

class _FakeAuth extends AuthService {
  _FakeAuth(this.children);

  final List<Child> children;
  int logouts = 0;

  @override
  Future<List<Child>> getChildren() async => children;

  @override
  Future<MeResponse> getMe() async => MeResponse(
    id: 1,
    email: 'padre@mail.com',
    firstName: 'Marta',
    lastName: 'Pérez',
    role: 'PARENT',
    hasChildren: children.isNotEmpty,
    hasPaymentPin: false,
    mustChangePassword: false,
  );

  @override
  Future<void> logout() async => logouts++;
}

class _Shell {
  _Shell(this.auth, this.provider);

  final _FakeAuth auth;
  final ChildrenProvider provider;
}

Future<_Shell> _open(
  WidgetTester tester, {
  List<Child>? children,
  Size size = const Size(390, 844),
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  final original = BaseApiService.httpClient;
  // Tabs load their data through the real services: answer "nothing found".
  BaseApiService.httpClient = MockClient(
    (_) async => http.Response('{"detail":"n/a"}', 404),
  );
  addTearDown(() => BaseApiService.httpClient = original);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final auth = _FakeAuth(children ?? [_child(1, 'Ana'), _child(2, 'Luis')]);
  final provider = ChildrenProvider(authService: auth);
  await provider.ensureLoaded();
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: ParentShell(authService: auth),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  return _Shell(auth, provider);
}

Future<void> _tapNav(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(CustomBottomNav),
      matching: find.text(label),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _drain(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 10));

void main() {
  testWidgets('starts on Inicio and builds only that tab', (tester) async {
    await _open(tester);

    expect(find.byType(ChildrenListScreen), findsOneWidget);
    expect(find.byType(ParentMenuTab, skipOffstage: false), findsNothing);
    expect(find.byType(OrdersScreen, skipOffstage: false), findsNothing);
    expect(
      find.byType(WalletRechargeScreen, skipOffstage: false),
      findsNothing,
    );
    await _drain(tester);
  });

  testWidgets('each bottom destination shows its own tab', (tester) async {
    await _open(tester);

    await _tapNav(tester, 'Menú');
    expect(find.byType(ParentMenuTab), findsOneWidget);
    expect(find.byType(ChildrenListScreen), findsNothing);

    await _tapNav(tester, 'Pedidos');
    expect(find.byType(OrdersScreen), findsOneWidget);
    expect(find.byType(ParentMenuTab), findsNothing);

    await _tapNav(tester, 'Billetera');
    expect(find.byType(WalletRechargeScreen), findsOneWidget);
    expect(find.byType(OrdersScreen), findsNothing);

    await _tapNav(tester, 'Inicio');
    expect(find.byType(ChildrenListScreen), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('a visited tab keeps its state when the user comes back', (
    tester,
  ) async {
    await _open(tester);
    await _tapNav(tester, 'Billetera');
    final wallet = tester.state(find.byType(WalletRechargeScreen));

    await _tapNav(tester, 'Inicio');
    await _tapNav(tester, 'Billetera');

    expect(tester.state(find.byType(WalletRechargeScreen)), same(wallet));
    await _drain(tester);
  });

  // ff38dec: the bottom nav does not stack screens, it swaps tabs.
  testWidgets('switching tabs never pushes routes', (tester) async {
    await _open(tester);

    await _tapNav(tester, 'Menú');
    await _tapNav(tester, 'Pedidos');

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isFalse);
    await _drain(tester);
  });

  testWidgets('without children only Inicio is reachable', (tester) async {
    await _open(tester, children: const []);

    await _tapNav(tester, 'Menú');

    expect(find.text('Sin hijos registrados'), findsOneWidget);
    expect(find.byType(ChildrenListScreen), findsOneWidget);
    expect(find.byType(ParentMenuTab), findsNothing);
    await _drain(tester);
  });

  group('requests from other screens', () {
    testWidgets('a movements request opens Billetera for that child', (
      tester,
    ) async {
      final shell = await _open(tester);

      ParentNavigation.walletMovements.value = const WalletMovementsRequest(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(WalletRechargeScreen), findsOneWidget);
      expect(shell.provider.selectedChild!.id, 2);
      await _drain(tester);
    });

    testWidgets('a recharge request opens Billetera for that child', (
      tester,
    ) async {
      final shell = await _open(tester);

      ParentNavigation.walletRecharge.value = const WalletRechargeRequest(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(WalletRechargeScreen), findsOneWidget);
      expect(shell.provider.selectedChild!.id, 2);
      await _drain(tester);
    });

    testWidgets('stops listening once the shell is closed', (tester) async {
      await _open(tester);
      await tester.pumpWidget(const SizedBox());

      ParentNavigation.walletMovements.value = const WalletMovementsRequest(1);
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('profile and session', () {
    testWidgets('the bubble shows the initial and opens the profile', (
      tester,
    ) async {
      await _open(tester);

      expect(find.byType(ProfileBubble), findsOneWidget);
      expect(find.text('M'), findsOneWidget);

      await tester.tap(find.byType(ProfileBubble));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(ProfileScreen), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('logging out asks first, then returns to the login', (
      tester,
    ) async {
      final shell = await _open(tester);
      await tester.tap(find.byType(ProfileBubble));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      await tester.tap(find.text('Cerrar sesión').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.text('¿Estás seguro de que quieres cerrar tu sesión?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(shell.auth.logouts, 0);

      await tester.tap(find.text('Cerrar sesión').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Cerrar sesión'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(shell.auth.logouts, 1);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(ParentShell), findsNothing);
      await _drain(tester);
    });
  });
}
