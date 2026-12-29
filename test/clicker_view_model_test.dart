import 'dart:async';

import 'package:autoclickmobileapp/data/models/click_configuration.dart';
import 'package:autoclickmobileapp/data/models/click_point.dart';
import 'package:autoclickmobileapp/data/storage/settings_storage.dart';
import 'package:autoclickmobileapp/features/clicker/domain/clicker_status.dart';
import 'package:autoclickmobileapp/features/clicker/presentation/clicker_view_model.dart';
import 'package:autoclickmobileapp/services/native_bridge_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeNativeBridgeClient implements NativeBridgeClient {
  bool accessibilityGranted;
  bool overlayGranted;
  bool startSucceeds;
  bool overlayShown = false;
  bool pickerShown = false;

  ClickConfiguration? lastStartedConfig;
  ClickConfiguration? lastSyncedOverlayConfig;
  int pauseCalls = 0;
  int resumeCalls = 0;
  int stopCalls = 0;
  int showOverlayCalls = 0;
  int hideOverlayCalls = 0;
  int syncOverlayCalls = 0;
  int startPickerCalls = 0;
  int cancelPickerCalls = 0;
  int openAccessibilityCalls = 0;
  int openOverlayCalls = 0;

  NativeRuntimeSnapshot runtimeState = const NativeRuntimeSnapshot();

  final StreamController<NativeBridgeEvent> _controller =
      StreamController<NativeBridgeEvent>.broadcast();

  FakeNativeBridgeClient({
    this.accessibilityGranted = true,
    this.overlayGranted = false,
    this.startSucceeds = true,
  });

  void emitSnapshot(NativeRuntimeSnapshot snapshot) {
    runtimeState = snapshot;
    _controller.add(RuntimeStateBridgeEvent(snapshot));
  }

  void emitOverlayState({
    required bool overlayVisible,
    required bool pickerActive,
    String? lastError,
  }) {
    overlayShown = overlayVisible;
    pickerShown = pickerActive;
    _controller.add(
      OverlayStateBridgeEvent(
        overlayVisible: overlayVisible,
        pickerActive: pickerActive,
        lastError: lastError,
      ),
    );
  }

  void emitPickedPoint(int x, int y) {
    pickerShown = false;
    _controller.add(PointPickedBridgeEvent(x: x, y: y));
  }

  Future<void> close() => _controller.close();

  @override
  Future<bool> checkAccessibility() async => accessibilityGranted;

  @override
  Future<bool> checkOverlayPermission() async => overlayGranted;

  @override
  Future<bool> openAccessibilitySettings() async {
    openAccessibilityCalls += 1;
    return true;
  }

  @override
  Future<bool> openOverlaySettings() async {
    openOverlayCalls += 1;
    return true;
  }

  @override
  Future<BridgeActionResult> startClicker(ClickConfiguration configuration) async {
    lastStartedConfig = configuration;
    if (!accessibilityGranted) {
      return const BridgeActionResult.failure(
        errorCode: 'ACCESSIBILITY_NOT_ENABLED',
        message: 'Accessibility disabled',
      );
    }
    if (!startSucceeds) {
      return const BridgeActionResult.failure(
        errorCode: 'START_FAILED',
        message: 'Mock failure',
      );
    }
    return const BridgeActionResult.ok();
  }

  @override
  Future<bool> pauseClicker() async {
    pauseCalls += 1;
    return true;
  }

  @override
  Future<bool> resumeClicker() async {
    resumeCalls += 1;
    return true;
  }

  @override
  Future<bool> stopClicker() async {
    stopCalls += 1;
    return true;
  }

  @override
  Future<NativeRuntimeSnapshot> getRuntimeState() async => runtimeState;

  @override
  Future<BridgeActionResult> showOverlay(ClickConfiguration configuration) async {
    showOverlayCalls += 1;
    if (!overlayGranted) {
      return const BridgeActionResult.failure(
        errorCode: 'OVERLAY_PERMISSION_DENIED',
        message: 'Display over other apps permission is disabled.',
      );
    }
    overlayShown = true;
    lastSyncedOverlayConfig = configuration;
    return const BridgeActionResult.ok();
  }

  @override
  Future<bool> hideOverlay() async {
    hideOverlayCalls += 1;
    overlayShown = false;
    pickerShown = false;
    return true;
  }

  @override
  Future<bool> isOverlayVisible() async => overlayShown;

  @override
  Future<bool> isPickerActive() async => pickerShown;

  @override
  Future<bool> syncOverlayConfig(ClickConfiguration configuration) async {
    syncOverlayCalls += 1;
    lastSyncedOverlayConfig = configuration;
    return true;
  }

  @override
  Future<BridgeActionResult> startPointPicker() async {
    startPickerCalls += 1;
    if (!overlayGranted) {
      return const BridgeActionResult.failure(
        errorCode: 'OVERLAY_PERMISSION_DENIED',
        message: 'Overlay permission denied',
      );
    }
    pickerShown = true;
    return const BridgeActionResult.ok();
  }

  @override
  Future<bool> cancelPointPicker() async {
    cancelPickerCalls += 1;
    pickerShown = false;
    return true;
  }

  @override
  Stream<NativeBridgeEvent> bridgeEvents() => _controller.stream;

  @override
  Stream<NativeRuntimeSnapshot> runtimeEvents() => _controller.stream
      .where((e) => e is RuntimeStateBridgeEvent)
      .map((e) => (e as RuntimeStateBridgeEvent).snapshot);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ClickerViewModel', () {
    test('blocks start when Accessibility Service is not granted', () async {
      final bridge = FakeNativeBridgeClient(accessibilityGranted: false);
      final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await vm.initialize();
      final started = await vm.start();

      expect(started, isFalse);
      expect(vm.status, equals(ClickerStatus.error));
      expect(vm.errorMessage, contains('Accessibility'));
      expect(bridge.lastStartedConfig, isNull);
    });

    test('blocks start when all points are disabled', () async {
      final bridge = FakeNativeBridgeClient(accessibilityGranted: true);
      final config = ClickConfiguration(
        intervalMs: 100,
        pointDelayMs: 50,
        loopMode: LoopMode.unlimited,
        points: [ClickPoint(x: 100, y: 100, enabled: false)],
      );
      final vm = ClickerViewModel(
        configuration: config,
        bridge: bridge,
        storage: SettingsStorage(),
      );
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      final started = await vm.start();
      expect(started, isFalse);
      expect(vm.status, equals(ClickerStatus.error));
      expect(vm.errorMessage, contains('Enable at least one'));
    });

    test('runs full start -> telemetry -> pause -> resume -> stop lifecycle', () async {
      final bridge = FakeNativeBridgeClient(accessibilityGranted: true);
      final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await vm.initialize();
      expect(await vm.start(), isTrue);
      expect(vm.status, equals(ClickerStatus.running));
      expect(bridge.lastStartedConfig, isNotNull);

      bridge.emitSnapshot(
        const NativeRuntimeSnapshot(
          status: ClickerStatus.running,
          clickCount: 7,
          completedLoops: 2,
          currentPointIndex: 1,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(vm.clickCount, equals(7));
      expect(vm.completedLoops, equals(2));
      expect(vm.currentPointDisplay(), equals('2 / 3'));

      expect(await vm.pause(), isTrue);
      expect(vm.status, equals(ClickerStatus.paused));
      expect(bridge.pauseCalls, equals(1));

      expect(await vm.start(), isTrue);
      expect(vm.status, equals(ClickerStatus.running));
      expect(bridge.resumeCalls, equals(1));

      expect(await vm.stop(), isTrue);
      expect(vm.status, equals(ClickerStatus.stopped));
      expect(vm.clickCount, equals(0));
      expect(bridge.stopCalls, equals(1));
    });

    test('locks config edits during active session and persists edits when idle', () async {
      final bridge = FakeNativeBridgeClient(accessibilityGranted: true);
      final storage = SettingsStorage();
      final vm = ClickerViewModel(bridge: bridge, storage: storage);
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await vm.initialize();
      expect(
        await vm.addPoint(ClickPoint(label: 'Target 4', x: 222, y: 333)),
        isTrue,
      );
      expect(vm.configuration.points.length, equals(4));

      final persisted = await storage.loadConfiguration();
      expect(persisted, isNotNull);
      expect(persisted!.points.length, equals(4));

      await vm.start();
      expect(
        await vm.updateTiming(intervalMs: 500, pointDelayMs: 100),
        isFalse,
      );
      expect(vm.errorMessage, contains('Stop the active click session'));

      await vm.stop();
      expect(
        await vm.updateTiming(intervalMs: 500, pointDelayMs: 100),
        isTrue,
      );
      expect(vm.configuration.intervalMs, equals(500));
    });
  });

  group('Floating Overlay & Coordinate Picker', () {
    test('blocks showOverlay and startPointPicker when overlay permission is denied', () async {
      final bridge = FakeNativeBridgeClient(overlayGranted: false);
      final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await vm.initialize();

      expect(await vm.showOverlay(), isFalse);
      expect(vm.overlayVisible, isFalse);
      expect(vm.errorMessage, contains('Display over other apps'));
      expect(bridge.showOverlayCalls, equals(0));

      expect(await vm.startPointPicker(), isFalse);
      expect(vm.pickerActive, isFalse);
      expect(bridge.startPickerCalls, equals(0));
    });

    test('shows overlay, auto-syncs config updates, and responds to native close event', () async {
      final bridge = FakeNativeBridgeClient(overlayGranted: true);
      final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await vm.initialize();
      expect(await vm.showOverlay(), isTrue);
      expect(vm.overlayVisible, isTrue);
      expect(bridge.showOverlayCalls, equals(1));

      expect(await vm.updateTiming(intervalMs: 220, pointDelayMs: 30), isTrue);
      expect(bridge.syncOverlayCalls, equals(1));
      expect(bridge.lastSyncedOverlayConfig?.intervalMs, equals(220));

      bridge.emitOverlayState(overlayVisible: false, pickerActive: false);
      await Future<void>.delayed(Duration.zero);
      expect(vm.overlayVisible, isFalse);
      expect(vm.overlayStatusLabel(), equals('Hidden'));
    });

    test('adds and persists picked coordinate from floating crosshair and ignores invalid coords', () async {
      final bridge = FakeNativeBridgeClient(overlayGranted: true);
      final storage = SettingsStorage();
      final vm = ClickerViewModel(bridge: bridge, storage: storage);
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await vm.initialize();
      await vm.showOverlay();
      expect(await vm.startPointPicker(), isTrue);
      expect(vm.pickerActive, isTrue);

      bridge.emitPickedPoint(412, 888);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(vm.pickerActive, isFalse);
      expect(vm.configuration.points.length, equals(4));
      expect(vm.configuration.points.last.x, equals(412));
      expect(vm.configuration.points.last.y, equals(888));
      expect(vm.infoMessage, contains('(412, 888)'));
      expect(bridge.syncOverlayCalls, greaterThanOrEqualTo(1));

      final saved = await storage.loadConfiguration();
      expect(saved, isNotNull);
      expect(saved!.points.length, equals(4));

      // Out-of-bounds native coordinate should be safely rejected without crashing.
      bridge.emitPickedPoint(-5, 200);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(vm.configuration.points.length, equals(4));
      expect(vm.errorMessage, contains('Ignored invalid coordinate'));
    });

    test('atomic updateSettings performs a single overlay sync and validates all fields', () async {
      final bridge = FakeNativeBridgeClient(overlayGranted: true);
      final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await vm.initialize();
      await vm.showOverlay();

      final saved = await vm.updateSettings(
        intervalMs: 300,
        pointDelayMs: 60,
        useCustomDelay: true,
        loopMode: LoopMode.finite,
        loopCount: 15,
      );

      expect(saved, isTrue);
      expect(bridge.syncOverlayCalls, equals(1));
      expect(vm.configuration.intervalMs, equals(300));
      expect(vm.configuration.loopMode, equals(LoopMode.finite));
      expect(vm.configuration.loopCount, equals(15));
      expect(vm.configuration.useCustomDelay, isTrue);

      final invalid = await vm.updateSettings(
        intervalMs: 300,
        pointDelayMs: 60,
        useCustomDelay: true,
        loopMode: LoopMode.finite,
        loopCount: 0,
      );
      expect(invalid, isFalse);
      expect(bridge.syncOverlayCalls, equals(1));
    });

    test('start cancels active point picker and syncWithNative reconciles revoked permissions', () async {
      final bridge = FakeNativeBridgeClient(accessibilityGranted: true, overlayGranted: true);
      final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await vm.initialize();
      await vm.showOverlay();
      await vm.startPointPicker();
      expect(vm.pickerActive, isTrue);

      expect(await vm.start(), isTrue);
      expect(vm.pickerActive, isFalse);
      expect(bridge.cancelPickerCalls, equals(1));

      // Simulate user revoking both permissions in Android Settings and returning to app.
      bridge.accessibilityGranted = false;
      bridge.overlayGranted = false;
      bridge.overlayShown = false;
      bridge.runtimeState = const NativeRuntimeSnapshot(status: ClickerStatus.stopped);

      await vm.syncWithNative();
      expect(vm.accessibilityGranted, isFalse);
      expect(vm.overlayGranted, isFalse);
      expect(vm.isRunning, isFalse);
      expect(vm.overlayVisible, isFalse);
    });

    test('guards point removal at last remaining point and supports update/toggle/reset', () async {
      final bridge = FakeNativeBridgeClient(accessibilityGranted: true, overlayGranted: true);
      final vm = ClickerViewModel(
        configuration: ClickConfiguration(
          intervalMs: 100,
          pointDelayMs: 50,
          loopMode: LoopMode.unlimited,
          points: [ClickPoint(id: 'only-1', label: 'Solo', x: 100, y: 200)],
        ),
        bridge: bridge,
        storage: SettingsStorage(),
      );
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      expect(await vm.removePoint('only-1'), isFalse);
      expect(vm.errorMessage, contains('At least one click point'));

      expect(await vm.togglePoint('only-1', false), isTrue);
      expect(vm.configuration.hasEnabledPoints, isFalse);

      expect(
        await vm.updatePoint('only-1', ClickPoint(label: 'Renamed', x: 150, y: 250, enabled: true)),
        isTrue,
      );
      expect(vm.configuration.points.first.label, equals('Renamed'));
      expect(vm.configuration.points.first.id, equals('only-1'));

      expect(await vm.resetToDefaults(), isTrue);
      expect(vm.configuration.points.length, equals(3));
    });
  });
}
