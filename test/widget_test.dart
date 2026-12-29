import 'package:autoclickmobileapp/data/storage/settings_storage.dart';
import 'package:autoclickmobileapp/features/clicker/domain/clicker_status.dart';
import 'package:autoclickmobileapp/features/clicker/presentation/clicker_view_model.dart';
import 'package:autoclickmobileapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'clicker_view_model_test.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('app loads dashboard with permissions, floating overlay, controls, and click points', (
    WidgetTester tester,
  ) async {
    final bridge = FakeNativeBridgeClient(accessibilityGranted: false, overlayGranted: false);
    final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
    addTearDown(() async {
      vm.dispose();
      await bridge.close();
    });

    await tester.pumpWidget(AutoClickApp(viewModel: vm));
    await tester.pumpAndSettle();

    expect(find.text('Auto Clicker'), findsOneWidget);
    expect(find.text('Android Permissions'), findsOneWidget);
    expect(find.text('Floating Overlay'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    expect(find.text('Configuration'), findsOneWidget);
    expect(find.text('Click Points'), findsOneWidget);

    await tester.tap(find.byKey(const Key('primary_action_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('error_banner')), findsOneWidget);
  });

  testWidgets('starts, receives live native click count, pauses, and stops', (
    WidgetTester tester,
  ) async {
    final bridge = FakeNativeBridgeClient(accessibilityGranted: true, overlayGranted: true);
    final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
    addTearDown(() async {
      vm.dispose();
      await bridge.close();
    });

    await tester.pumpWidget(AutoClickApp(viewModel: vm));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('primary_action_button')));
    await tester.tap(find.byKey(const Key('primary_action_button')));
    await tester.pump();

    expect(find.text('Running'), findsOneWidget);

    bridge.emitSnapshot(
      const NativeRuntimeSnapshot(
        status: ClickerStatus.running,
        clickCount: 14,
        completedLoops: 4,
        currentPointIndex: 2,
      ),
    );
    await tester.pump();

    expect(find.text('14'), findsOneWidget);
    expect(find.text('3 / 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pause_button')));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('RESUME'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stop_button')));
    await tester.pump();
    expect(find.text('Stopped'), findsOneWidget);
  });

  testWidgets('shows floating bar, picks coordinate from crosshair event, and hides bar', (
    WidgetTester tester,
  ) async {
    final bridge = FakeNativeBridgeClient(accessibilityGranted: true, overlayGranted: true);
    final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
    addTearDown(() async {
      vm.dispose();
      await bridge.close();
    });

    await tester.pumpWidget(AutoClickApp(viewModel: vm));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('toggle_overlay_button')));
    await tester.tap(find.byKey(const Key('toggle_overlay_button')));
    await tester.pumpAndSettle();

    expect(find.text('Hide Floating Bar'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pick_point_button')));
    await tester.pumpAndSettle();
    expect(find.text('Cancel Picker'), findsOneWidget);
    expect(find.text('Picking Target'), findsOneWidget);

    bridge.emitPickedPoint(412, 888);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('info_banner')), findsOneWidget);
    expect(find.textContaining('(412, 888)'), findsWidgets);
    expect(find.text('Pick Point'), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle_overlay_button')));
    await tester.pumpAndSettle();
    expect(find.text('Show Floating Bar'), findsOneWidget);
    expect(find.text('Hidden'), findsOneWidget);
  });

  testWidgets('allows adding a click point and editing timing configuration', (
    WidgetTester tester,
  ) async {
    final bridge = FakeNativeBridgeClient(accessibilityGranted: true);
    final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
    addTearDown(() async {
      vm.dispose();
      await bridge.close();
    });

    await tester.pumpWidget(AutoClickApp(viewModel: vm));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('add_point_button')));
    await tester.tap(find.byKey(const Key('add_point_button')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('point_label_field')), 'Next Slide');
    await tester.enterText(find.byKey(const Key('point_x_field')), '360');
    await tester.enterText(find.byKey(const Key('point_y_field')), '920');
    await tester.tap(find.byKey(const Key('save_point_button')));
    await tester.pumpAndSettle();

    expect(find.text('Next Slide'), findsOneWidget);
    expect(find.textContaining('(360, 920)'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('edit_config_button')));
    await tester.tap(find.byKey(const Key('edit_config_button')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('interval_field')), '250');
    await tester.tap(find.byKey(const Key('save_config_button')));
    await tester.pumpAndSettle();

    expect(find.text('250 ms'), findsOneWidget);
  });

  testWidgets('requires confirmation before resetting configuration and renders cleanly on 320px width', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bridge = FakeNativeBridgeClient(accessibilityGranted: true, overlayGranted: true);
    final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
    addTearDown(() async {
      vm.dispose();
      await bridge.close();
    });

    await tester.pumpWidget(AutoClickApp(viewModel: vm));
    await tester.pumpAndSettle();

    await vm.updateTiming(intervalMs: 444, pointDelayMs: 50);
    await tester.pumpAndSettle();
    expect(find.text('444 ms'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('reset_config_button')));
    await tester.tap(find.byKey(const Key('reset_config_button')));
    await tester.pumpAndSettle();
    expect(find.text('Reset Configuration?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('444 ms'), findsOneWidget);

    await tester.tap(find.byKey(const Key('reset_config_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_reset_button')));
    await tester.pumpAndSettle();
    expect(find.text('100 ms'), findsOneWidget);
  });
}
