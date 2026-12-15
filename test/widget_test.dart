import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:wirelessconnect/core/adb_service.dart';
import 'package:wirelessconnect/core/app_theme.dart';
import 'package:wirelessconnect/core/device_provider.dart';
import 'package:wirelessconnect/core/logger.dart';
import 'package:wirelessconnect/features/pairing/pairing_dialog.dart';
import 'package:wirelessconnect/features/setup/setup_dialog.dart';
import 'package:wirelessconnect/widgets/control_panel/control_panel.dart';
import 'package:wirelessconnect/widgets/phone_frame/phone_frame_widget.dart';
import 'package:wirelessconnect/widgets/sidebar/device_sidebar.dart';

Widget _host(Widget child, DeviceProvider p) => MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: p),
        ChangeNotifierProvider.value(value: AppLogger.instance),
      ],
      child: MaterialApp(theme: AppTheme.dark, home: Scaffold(body: child)),
    );

void main() {
  test('shell quoting neutralises injection', () {
    expect(AdbService.q('/sdcard/a b'), "'/sdcard/a b'");
    expect(AdbService.q("/sdcard/x'; rm -rf /; '"), "'/sdcard/x'\\''; rm -rf /; '\\'''");
  });

  testWidgets('main panes render with no device', (t) async {
    final p = DeviceProvider();
    await t.binding.setSurfaceSize(const Size(1120, 740));
    await t.pumpWidget(_host(
      const Row(children: [DeviceSidebar(), Expanded(child: PhoneStage()), ControlPanel()]),
      p,
    ));
    expect(find.text('Connect your phone'), findsOneWidget);
  });

  testWidgets('dialogs render', (t) async {
    final p = DeviceProvider();
    await t.binding.setSurfaceSize(const Size(1120, 740));
    await t.pumpWidget(_host(const PairingDialog(), p));
    await t.pump();
    expect(find.text('Add a phone'), findsOneWidget);
    await t.tap(find.text('Pairing code'));
    await t.pump();
    expect(find.text('Pair and connect'), findsOneWidget);
    await t.tap(find.text('IP & port'));
    await t.pump();
    expect(find.text('Connect'), findsOneWidget);

    await t.pumpWidget(_host(const SetupDialog(), p));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(find.text('Set up screen mirroring'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump(const Duration(seconds: 1));
  });
}
