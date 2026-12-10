import 'package:delycattessen_flutter/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A screen size the app must render on without overlaps (RNF-02: Android 10+
/// across screen sizes). [size] is in logical pixels.
class DeviceProfile {
  const DeviceProfile(this.name, this.size, {this.pixelRatio = 2});

  final String name;
  final Size size;
  final double pixelRatio;

  @override
  String toString() => name;
}

/// Small phone up to tablets, and a landscape phone.
const deviceProfiles = <DeviceProfile>[
  DeviceProfile('small phone 320x568', Size(320, 568)),
  DeviceProfile('standard 360x640', Size(360, 640), pixelRatio: 3),
  DeviceProfile('standard 411x891', Size(411, 891), pixelRatio: 2.625),
  DeviceProfile('large phone 412x915', Size(412, 915), pixelRatio: 2.625),
  DeviceProfile('tablet 800x1280', Size(800, 1280)),
  DeviceProfile('tablet landscape 1024x768', Size(1024, 768)),
  DeviceProfile('landscape phone 740x360', Size(740, 360), pixelRatio: 3),
];

/// System font scales: default, a common accessibility step and the maximum.
const matrixTextScales = <double>[1.0, 1.3, 2.0];

/// Scales kept when a screen is heavy to build.
const matrixLightTextScales = <double>[1.0, 2.0];

/// Pumps [home] on [device] with [textScale], wrapped in the app theme. The
/// view is restored when the test ends. Frames are advanced by hand because
/// decorative animations never settle.
Future<void> pumpOnDevice(
  WidgetTester tester,
  Widget home, {
  required DeviceProfile device,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = device.pixelRatio;
  tester.view.physicalSize = device.size * device.pixelRatio;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Registers one test per device that renders the screen at every text scale
/// and fails on any framework exception (overflow, layout or build error).
///
/// [build] creates a fresh screen for each combination. [interact] runs after
/// the first frames, for screens that need a tap to reach the state under
/// test; [verify] checks critical content is still there.
void deviceMatrixTest(
  String description,
  Widget Function() build, {
  List<DeviceProfile> devices = deviceProfiles,
  List<double> textScales = matrixTextScales,
  Future<void> Function(WidgetTester tester)? interact,
  void Function(WidgetTester tester)? verify,
  Future<void> Function()? setUp,
}) {
  for (final device in devices) {
    testWidgets('$description @ ${device.name}', (tester) async {
      for (final scale in textScales) {
        final combo = '$description @ ${device.name}, text x$scale';
        await setUp?.call();
        await pumpOnDevice(tester, build(), device: device, textScale: scale);
        if (interact != null) {
          await interact(tester);
          await tester.pump(const Duration(milliseconds: 600));
        }

        expect(tester.takeException(), isNull, reason: combo);
        verify?.call(tester);

        // Unmount so timers, tickers and listeners of this combination end.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      }
    });
  }
}
