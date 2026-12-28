import 'dart:async';

import 'package:autoclickmobileapp/core/constants/app_constants.dart';
import 'package:autoclickmobileapp/data/models/click_configuration.dart';
import 'package:autoclickmobileapp/features/clicker/domain/clicker_status.dart';
import 'package:flutter/services.dart';

class BridgeActionResult {
  final bool success;
  final String? errorCode;
  final String? message;

  const BridgeActionResult({
    required this.success,
    this.errorCode,
    this.message,
  });

  const BridgeActionResult.ok() : this(success: true);

  const BridgeActionResult.failure({String? errorCode, String? message})
      : this(success: false, errorCode: errorCode, message: message);
}

abstract class NativeBridgeClient {
  Future<bool> checkAccessibility();
  Future<bool> checkOverlayPermission();
  Future<bool> openAccessibilitySettings();
  Future<bool> openOverlaySettings();
  Future<BridgeActionResult> startClicker(ClickConfiguration configuration);
  Future<bool> pauseClicker();
  Future<bool> resumeClicker();
  Future<bool> stopClicker();
  Future<NativeRuntimeSnapshot> getRuntimeState();
  Future<BridgeActionResult> showOverlay(ClickConfiguration configuration);
  Future<bool> hideOverlay();
  Future<bool> isOverlayVisible();
  Future<bool> isPickerActive();
  Future<bool> syncOverlayConfig(ClickConfiguration configuration);
  Future<BridgeActionResult> startPointPicker();
  Future<bool> cancelPointPicker();
  Stream<NativeBridgeEvent> bridgeEvents();
  Stream<NativeRuntimeSnapshot> runtimeEvents();
}

class NativeBridgeService implements NativeBridgeClient {
  static const MethodChannel _channel = MethodChannel(AppConstants.nativeMethodChannel);
  static const EventChannel _eventChannel = EventChannel(AppConstants.nativeEventChannel);

  Stream<NativeBridgeEvent>? _sharedBridgeEvents;

  @override
  Future<bool> checkAccessibility() => _invokeBool('checkAccessibility');

  @override
  Future<bool> checkOverlayPermission() => _invokeBool('checkOverlayPermission');

  @override
  Future<bool> openAccessibilitySettings() => _invokeBool('openAccessibilitySettings');

  @override
  Future<bool> openOverlaySettings() => _invokeBool('openOverlaySettings');

  @override
  Future<BridgeActionResult> startClicker(ClickConfiguration configuration) {
    return _invokeAction(
      'startClicker',
      arguments: configuration.toNativePayload(),
      rejectedCode: 'START_REJECTED',
      rejectedMessage: 'Native service could not start the click session.',
    );
  }

  @override
  Future<bool> stopClicker() => _invokeBool('stopClicker');

  @override
  Future<bool> pauseClicker() => _invokeBool('pauseClicker');

  @override
  Future<bool> resumeClicker() => _invokeBool('resumeClicker');

  @override
  Future<NativeRuntimeSnapshot> getRuntimeState() async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>('getRuntimeState');
      if (raw == null) return const NativeRuntimeSnapshot();
      return NativeRuntimeSnapshot.fromMap(raw);
    } on PlatformException {
      return const NativeRuntimeSnapshot();
    } on MissingPluginException {
      return const NativeRuntimeSnapshot();
    }
  }

  @override
  Future<BridgeActionResult> showOverlay(ClickConfiguration configuration) {
    return _invokeAction(
      'showOverlay',
      arguments: configuration.toNativePayload(),
      rejectedCode: 'OVERLAY_REJECTED',
      rejectedMessage: 'Unable to display the floating overlay.',
    );
  }

  @override
  Future<bool> hideOverlay() => _invokeBool('hideOverlay');

  @override
  Future<bool> isOverlayVisible() => _invokeBool('isOverlayVisible');

  @override
  Future<bool> isPickerActive() => _invokeBool('isPickerActive');

  @override
  Future<bool> syncOverlayConfig(ClickConfiguration configuration) =>
      _invokeBool('syncOverlayConfig', arguments: configuration.toNativePayload());

  @override
  Future<BridgeActionResult> startPointPicker() {
    return _invokeAction(
      'startPointPicker',
      rejectedCode: 'PICKER_REJECTED',
      rejectedMessage: 'Unable to open the floating coordinate picker.',
    );
  }

  @override
  Future<bool> cancelPointPicker() => _invokeBool('cancelPointPicker');

  @override
  Stream<NativeBridgeEvent> bridgeEvents() {
    _sharedBridgeEvents ??= _eventChannel.receiveBroadcastStream().transform(
      StreamTransformer<dynamic, NativeBridgeEvent>.fromHandlers(
        handleData: (dynamic data, EventSink<NativeBridgeEvent> sink) {
          if (data is Map<Object?, Object?>) {
            final parsed = NativeBridgeEvent.fromMap(data);
            if (parsed != null) {
              sink.add(parsed);
            }
          }
        },
        handleError: (Object error, StackTrace stackTrace, EventSink<NativeBridgeEvent> sink) {
          if (error is MissingPluginException || error is PlatformException) {
            return;
          }
          sink.addError(error, stackTrace);
        },
      ),
    );
    return _sharedBridgeEvents!;
  }

  @override
  Stream<NativeRuntimeSnapshot> runtimeEvents() {
    return bridgeEvents()
        .where((event) => event is RuntimeStateBridgeEvent)
        .map((event) => (event as RuntimeStateBridgeEvent).snapshot);
  }

  Future<BridgeActionResult> _invokeAction(
    String method, {
    Object? arguments,
    required String rejectedCode,
    required String rejectedMessage,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>(method, arguments);
      if (ok == true) {
        return const BridgeActionResult.ok();
      }
      return BridgeActionResult.failure(
        errorCode: rejectedCode,
        message: rejectedMessage,
      );
    } on PlatformException catch (e) {
      return BridgeActionResult.failure(
        errorCode: e.code,
        message: e.message ?? 'Native Android bridge error.',
      );
    } on MissingPluginException {
      return const BridgeActionResult.failure(
        errorCode: 'UNSUPPORTED_PLATFORM',
        message: 'Native Android service is unavailable on this platform.',
      );
    }
  }

  Future<bool> _invokeBool(String method, {Object? arguments}) async {
    try {
      final result = await _channel.invokeMethod<bool>(method, arguments);
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
