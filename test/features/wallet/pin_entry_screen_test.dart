import 'package:delycattessen_flutter/core/theme/app_theme.dart';
import 'package:delycattessen_flutter/features/wallet/screens/pin_entry_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Host {
  final result = ValueNotifier<Object?>('not closed');
  final created = <String>[];
  final verified = <String>[];
  Future<void> Function(String pin)? onCreate;
  Future<bool> Function(String pin)? onVerify;
}

Future<_Host> _open(
  WidgetTester tester, {
  required bool isCreating,
  Future<void> Function(String pin)? onCreate,
  Future<bool> Function(String pin)? onVerify,
  Size size = const Size(390, 844),
}) async {
  final host = _Host();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              host.result.value = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => PinEntryScreen(
                    isCreating: isCreating,
                    onCreate: (pin) async {
                      host.created.add(pin);
                      await onCreate?.call(pin);
                    },
                    onVerify: (pin) async {
                      host.verified.add(pin);
                      return onVerify == null ? true : await onVerify(pin);
                    },
                  ),
                ),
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

Future<void> _type(WidgetTester tester, int field, String text) async {
  await tester.enterText(find.byType(TextField).at(field), text);
  await tester.pump();
}

Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.text('Confirmar'));
  await tester.pumpAndSettle();
}

void main() {
  group('verify mode', () {
    testWidgets('asks for one PIN to confirm the payment', (tester) async {
      await _open(tester, isCreating: false);

      expect(find.text('Confirma tu pago'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('PIN'), findsOneWidget);
    });

    testWidgets('the field is hidden, numeric and limited to 4 digits', (
      tester,
    ) async {
      await _open(tester, isCreating: false);

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isTrue);
      expect(field.keyboardType, TextInputType.number);
      expect(field.maxLength, 4);
    });

    testWidgets('a PIN with fewer than 4 digits is not verified', (
      tester,
    ) async {
      final host = await _open(tester, isCreating: false);

      await _type(tester, 0, '12');
      await _confirm(tester);

      expect(find.text('El PIN debe tener 4 dígitos.'), findsOneWidget);
      expect(host.verified, isEmpty);
    });

    testWidgets('a correct PIN closes the screen with true', (tester) async {
      final host = await _open(tester, isCreating: false);

      await _type(tester, 0, '1234');
      await _confirm(tester);

      expect(host.verified, ['1234']);
      expect(host.result.value, isTrue);
      expect(find.byType(PinEntryScreen), findsNothing);
    });

    testWidgets('a wrong PIN shows the error and stays', (tester) async {
      final host = await _open(
        tester,
        isCreating: false,
        onVerify: (_) async => false,
      );

      await _type(tester, 0, '0000');
      await _confirm(tester);

      expect(find.text('PIN incorrecto.'), findsOneWidget);
      expect(find.byType(PinEntryScreen), findsOneWidget);
      expect(host.result.value, 'not closed');
    });

    testWidgets('a failing check shows the reason and can be retried', (
      tester,
    ) async {
      await _open(
        tester,
        isCreating: false,
        onVerify: (_) async => throw Exception('Sin conexión'),
      );

      await _type(tester, 0, '1234');
      await _confirm(tester);

      expect(find.text('No se pudo verificar el PIN'), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
      // The button is usable again.
      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Confirmar'),
      );
      expect(button.onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('the error line clears when the check starts again', (
      tester,
    ) async {
      var valid = false;
      await _open(tester, isCreating: false, onVerify: (_) async => valid);

      await _type(tester, 0, '0000');
      await _confirm(tester);
      expect(find.text('PIN incorrecto.'), findsOneWidget);

      valid = true;
      await _type(tester, 0, '1234');
      await _confirm(tester);
      expect(find.byType(PinEntryScreen), findsNothing);
    });
  });

  group('create mode', () {
    testWidgets('asks for the PIN and its confirmation', (tester) async {
      await _open(tester, isCreating: true);

      expect(find.text('Crea tu PIN de pago'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.text('Nuevo PIN'), findsOneWidget);
      expect(find.text('Confirma tu PIN'), findsOneWidget);
    });

    testWidgets('PINs that differ are not saved', (tester) async {
      final host = await _open(tester, isCreating: true);

      await _type(tester, 0, '1234');
      await _type(tester, 1, '4321');
      await _confirm(tester);

      expect(find.text('Los PIN no coinciden.'), findsOneWidget);
      expect(host.created, isEmpty);
    });

    testWidgets('a short PIN is rejected before comparing', (tester) async {
      final host = await _open(tester, isCreating: true);

      await _type(tester, 0, '123');
      await _type(tester, 1, '123');
      await _confirm(tester);

      expect(find.text('El PIN debe tener 4 dígitos.'), findsOneWidget);
      expect(host.created, isEmpty);
    });

    testWidgets('matching PINs are saved and the screen closes with true', (
      tester,
    ) async {
      final host = await _open(tester, isCreating: true);

      await _type(tester, 0, '1234');
      await _type(tester, 1, '1234');
      await _confirm(tester);

      expect(host.created, ['1234']);
      expect(host.verified, isEmpty);
      expect(host.result.value, isTrue);
    });

    testWidgets('a rejected PIN shows the reason and stays', (tester) async {
      final host = await _open(
        tester,
        isCreating: true,
        onCreate: (_) async => throw Exception('PIN demasiado simple'),
      );

      await _type(tester, 0, '1111');
      await _type(tester, 1, '1111');
      await _confirm(tester);

      expect(find.text('No se pudo crear el PIN'), findsOneWidget);
      expect(find.text('PIN demasiado simple'), findsOneWidget);
      expect(find.byType(PinEntryScreen), findsOneWidget);
      expect(host.result.value, 'not closed');
      await tester.pump(const Duration(seconds: 10));
    });
  });

  // cebc9f0: leaving the screen disposes its controllers without errors.
  testWidgets('closing the screen leaves no error behind', (tester) async {
    await _open(tester, isCreating: true);
    await _type(tester, 0, '12');

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(PinEntryScreen), findsNothing);
  });

  testWidgets('fits a small phone with big text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, isCreating: true, size: const Size(320, 568));

    expect(tester.takeException(), isNull);
  });
}
