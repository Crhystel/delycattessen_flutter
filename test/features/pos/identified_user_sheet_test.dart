import 'package:delycattessen_flutter/core/network/base_api_service.dart';
import 'package:delycattessen_flutter/core/theme/app_colors.dart';
import 'package:delycattessen_flutter/core/theme/app_theme.dart';
import 'package:delycattessen_flutter/features/pos/models/pos_identification_model.dart';
import 'package:delycattessen_flutter/features/pos/widgets/identified_user_sheet.dart';
import 'package:delycattessen_flutter/features/pos/widgets/pending_preorder_card.dart';
import 'package:delycattessen_flutter/features/pos/widgets/status_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

PendingPreOrder _order(int id, {String date = '2026-11-04'}) => PendingPreOrder(
  preOrderId: id,
  totalAmount: 5,
  createdAt: '2026-11-03',
  deliveryDate: date,
  items: [
    PendingPreOrderItem(dishName: 'Sopa', quantity: 2, priceAtPurchase: 2),
    PendingPreOrderItem(dishName: 'Jugo', quantity: 1, priceAtPurchase: 1),
  ],
);

IdentifiedUser _user({
  String fullName = 'Ana María Pérez',
  String role = 'STUDENT',
  double balance = 12.5,
  double? credit,
  String? institution = 'Martim Cereré',
  List<String> allergies = const [],
  List<PendingPreOrder> orders = const [],
  String method = 'QR_CODE',
}) => IdentifiedUser(
  userId: 1,
  username: 'ana',
  fullName: fullName,
  role: role,
  roleDisplay: role == 'TEACHER' ? 'Docente' : 'Estudiante',
  institution: institution,
  balance: balance,
  creditAccumulated: credit,
  allergies: allergies,
  pendingOrders: orders,
  identificationMethod: method,
);

Future<void> _pumpWidget(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(500, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

class _Host {
  final result = ValueNotifier<Object?>('not closed');
  http.Response Function(http.Request request)? backend;
  final requests = <String>[];
}

/// Opens the sheet like the POS does and records what it returns.
Future<_Host> _openSheet(WidgetTester tester, IdentifiedUser user) async {
  FlutterSecureStorage.setMockInitialValues({});
  final host = _Host();
  final original = BaseApiService.httpClient;
  BaseApiService.httpClient = MockClient((request) async {
    host.requests.add('${request.method} ${request.url.path}');
    return host.backend?.call(request) ?? http.Response('{}', 200);
  });
  addTearDown(() => BaseApiService.httpClient = original);
  await tester.binding.setSurfaceSize(const Size(500, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              host.result.value =
                  await showModalBottomSheet<IdentifiedUserAction>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    enableDrag: false,
                    isDismissible: false,
                    builder: (_) => IdentifiedUserSheet(user: user),
                  );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return host;
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('StatusCard', () {
    Widget card({String? actionLabel, VoidCallback? onAction, Widget? child}) =>
        StatusCard(
          accent: AppColors.danger500,
          background: AppColors.dangerBg,
          icon: Icons.warning,
          title: 'Alergias detectadas',
          subtitle: 'Tienes alergias registradas',
          count: 4,
          actionLabel: actionLabel,
          onAction: onAction,
          child: child,
        );

    testWidgets('shows the title, subtitle and counter', (tester) async {
      await _pumpWidget(tester, card());

      expect(find.text('Alergias detectadas'), findsOneWidget);
      expect(find.text('Tienes alergias registradas'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
    });

    testWidgets('has no link without a label and shows its content', (
      tester,
    ) async {
      await _pumpWidget(tester, card(child: const Text('contenido')));

      expect(find.text('contenido'), findsOneWidget);
      expect(find.byType(InkWell), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });

    testWidgets('the link calls onAction', (tester) async {
      var taps = 0;
      await _pumpWidget(
        tester,
        card(actionLabel: 'Ver detalles', onAction: () => taps++),
      );

      await tester.tap(find.text('Ver detalles'));

      expect(taps, 1);
    });
  });

  group('PendingPreOrderCard', () {
    Widget card({
      PendingPreOrder? order,
      bool delivered = false,
      bool submitting = false,
      VoidCallback? onDeliver,
    }) => PendingPreOrderCard(
      preOrder: order ?? _order(1),
      isDelivered: delivered,
      isSubmitting: submitting,
      onDeliver: onDeliver ?? () {},
    );

    testWidgets('lists the dishes with their quantity and the date', (
      tester,
    ) async {
      await _pumpWidget(tester, card());

      expect(find.text('Pedido pendiente por entregar'), findsOneWidget);
      expect(find.text('Fecha de entrega: 2026-11-04'), findsOneWidget);
      expect(find.text('Sopa'), findsOneWidget);
      expect(find.text('Jugo'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('hides the delivery date when the backend sends none', (
      tester,
    ) async {
      await _pumpWidget(tester, card(order: _order(1, date: '')));

      expect(find.textContaining('Fecha de entrega'), findsNothing);
    });

    testWidgets('the button asks to deliver', (tester) async {
      var delivered = 0;
      await _pumpWidget(tester, card(onDeliver: () => delivered++));

      await tester.tap(find.text('Marcar como entregado'));

      expect(delivered, 1);
    });

    testWidgets('while confirming the button is disabled', (tester) async {
      var delivered = 0;
      await _pumpWidget(
        tester,
        card(submitting: true, onDeliver: () => delivered++),
      );

      expect(find.text('Confirmando...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Confirmando...'), warnIfMissed: false);
      expect(delivered, 0);
    });

    testWidgets('once delivered it shows the badge and no button', (
      tester,
    ) async {
      await _pumpWidget(tester, card(delivered: true));

      expect(find.text('Entregado'), findsOneWidget);
      expect(find.byType(ElevatedButton), findsNothing);
    });
  });

  group('IdentifiedUserSheet', () {
    testWidgets('greets by first name with role and institution', (
      tester,
    ) async {
      await _openSheet(tester, _user());

      expect(find.text('Hola Ana!'), findsOneWidget);
      expect(find.text('Estudiante · Martim Cereré'), findsOneWidget);
      expect(find.text('Identificación exitosa'), findsOneWidget);
    });

    testWidgets('falls back to the username and "Sin institución"', (
      tester,
    ) async {
      await _openSheet(tester, _user(fullName: ' ', institution: null));

      expect(find.text('Hola ana!'), findsOneWidget);
      expect(find.textContaining('Sin institución'), findsOneWidget);
    });

    testWidgets('a student sees the balance in favour', (tester) async {
      await _openSheet(tester, _user());

      expect(find.text('Saldo a favor'), findsOneWidget);
      expect(find.text('\$12.50'), findsOneWidget);
    });

    testWidgets('a teacher sees what was consumed this month', (tester) async {
      await _openSheet(tester, _user(role: 'TEACHER', credit: 7.25));

      expect(find.text('Consumido este mes'), findsOneWidget);
      expect(find.text('\$7.25'), findsOneWidget);
      expect(find.text('Saldo a favor'), findsNothing);
    });

    testWidgets('a teacher without credit data shows no amount', (
      tester,
    ) async {
      await _openSheet(tester, _user(role: 'TEACHER'));

      expect(find.text('Consumido este mes'), findsNothing);
      expect(find.text('Saldo a favor'), findsNothing);
    });

    testWidgets('names how the user was identified', (tester) async {
      await _openSheet(tester, _user(method: 'FACE_RECOGNITION'));
      expect(find.text('Método: Reconocimiento facial'), findsOneWidget);
    });

    testWidgets('names the QR method too', (tester) async {
      await _openSheet(tester, _user(method: 'QR_CODE'));
      expect(find.text('Método: Código QR'), findsOneWidget);
    });

    testWidgets('shows no alert cards when there is nothing to warn', (
      tester,
    ) async {
      await _openSheet(tester, _user());

      expect(find.byType(StatusCard), findsNothing);
    });

    group('allergies', () {
      testWidgets('few allergies are all shown without an expand link', (
        tester,
      ) async {
        await _openSheet(tester, _user(allergies: ['Maní', 'Gluten']));

        expect(find.text('Alergias detectadas'), findsOneWidget);
        expect(find.text('Maní'), findsOneWidget);
        expect(find.text('Gluten'), findsOneWidget);
        expect(find.text('Ver todas las alergias'), findsNothing);
      });

      testWidgets('many allergies collapse to three and expand on demand', (
        tester,
      ) async {
        await _openSheet(
          tester,
          _user(allergies: ['Maní', 'Gluten', 'Soya', 'Huevo', 'Lácteos']),
        );

        expect(find.text('Soya'), findsOneWidget);
        expect(find.text('Huevo'), findsNothing);

        await _tapText(tester, 'Ver todas las alergias');
        expect(find.text('Huevo'), findsOneWidget);
        expect(find.text('Lácteos'), findsOneWidget);

        await _tapText(tester, 'Ver menos');
        expect(find.text('Huevo'), findsNothing);
      });
    });

    group('pre-orders', () {
      testWidgets('are summarised and their detail stays hidden', (
        tester,
      ) async {
        await _openSheet(tester, _user(orders: [_order(1)]));

        expect(find.text('Preórdenes'), findsOneWidget);
        expect(find.text('Tienes 1 preorden para hoy'), findsOneWidget);
        expect(find.byType(PendingPreOrderCard), findsNothing);
      });

      testWidgets('the count is plural for several and detail toggles', (
        tester,
      ) async {
        await _openSheet(tester, _user(orders: [_order(1), _order(2)]));

        expect(find.text('Tienes 2 preórdenes para hoy'), findsOneWidget);

        await _tapText(tester, 'Ver detalles');
        expect(find.byType(PendingPreOrderCard), findsNWidgets(2));

        await _tapText(tester, 'Ocultar detalles');
        expect(find.byType(PendingPreOrderCard), findsNothing);
      });

      testWidgets('delivering one confirms it and tells the cashier', (
        tester,
      ) async {
        final host = await _openSheet(tester, _user(orders: [_order(7)]));

        await _tapText(tester, 'Ver detalles');
        await _tapText(tester, 'Marcar como entregado');

        expect(host.requests.last, endsWith('/7/deliver/'));
        expect(find.text('Entrega confirmada'), findsOneWidget);
        expect(find.text('Entregado'), findsOneWidget);
        expect(find.text('Marcar como entregado'), findsNothing);
        await tester.pump(const Duration(seconds: 10));
      });

      testWidgets('a failed delivery shows the reason and can be retried', (
        tester,
      ) async {
        final host = await _openSheet(tester, _user(orders: [_order(7)]));
        host.backend = (_) =>
            http.Response('{"detail":"Ya fue entregado"}', 400);

        await _tapText(tester, 'Ver detalles');
        await _tapText(tester, 'Marcar como entregado');

        expect(find.text('No se pudo confirmar la entrega'), findsOneWidget);
        expect(find.text('Ya fue entregado'), findsOneWidget);
        expect(find.text('Entregado'), findsNothing);
        expect(find.text('Marcar como entregado'), findsOneWidget);
        await tester.pump(const Duration(seconds: 10));
      });
    });

    group('closing', () {
      testWidgets('"Ver productos" returns the add-products action', (
        tester,
      ) async {
        final host = await _openSheet(tester, _user());

        await _tapText(tester, 'Ver productos  →');

        expect(host.result.value, IdentifiedUserAction.addProducts);
        expect(find.byType(IdentifiedUserSheet), findsNothing);
      });

      testWidgets('"Terminar atención" closes without an action', (
        tester,
      ) async {
        final host = await _openSheet(tester, _user());

        await tester.tap(find.byTooltip('Terminar atención'));
        await tester.pumpAndSettle();

        expect(host.result.value, isNull);
        expect(find.byType(IdentifiedUserSheet), findsNothing);
      });

      testWidgets('the Android back button does not close it', (tester) async {
        final host = await _openSheet(tester, _user());

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byType(IdentifiedUserSheet), findsOneWidget);
        expect(host.result.value, 'not closed');
      });
    });
  });
}
