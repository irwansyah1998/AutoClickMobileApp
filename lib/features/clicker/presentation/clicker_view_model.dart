import 'dart:async';

import 'package:autoclickmobileapp/core/constants/app_constants.dart';
import 'package:autoclickmobileapp/core/utils/validators.dart';
import 'package:autoclickmobileapp/data/models/click_configuration.dart';
import 'package:autoclickmobileapp/data/models/click_point.dart';
import 'package:autoclickmobileapp/data/storage/settings_storage.dart';
import 'package:autoclickmobileapp/features/clicker/domain/clicker_status.dart';
import 'package:autoclickmobileapp/services/native_bridge_service.dart';
import 'package:flutter/foundation.dart';

class ClickerViewModel extends ChangeNotifier {
  final NativeBridgeClient _bridge;
  final SettingsStorage _storage;

  ClickConfiguration _configuration;
  ClickerStatus _status = ClickerStatus.idle;
  int _clickCount = 0;
  int _completedLoops = 0;
  int _elapsedSeconds = 0;
  int _currentPointIndex = 0;
  DateTime? _startedAt;

  bool _accessibilityGranted = false;
  bool _overlayGranted = false;
  bool _overlayVisible = false;
  bool _pickerActive = false;
  bool _isInitializing = false;
  bool _isBusy = false;
  bool _disposed = false;
  String? _errorMessage;
  String? _infoMessage;

  Timer? _elapsedTimer;
  StreamSubscription<NativeBridgeEvent>? _bridgeSub;

  ClickerViewModel({
    ClickConfiguration? configuration,
    NativeBridgeClient? bridge,
    SettingsStorage? storage,
  })  : _configuration = configuration ?? ClickConfiguration.defaults(),
        _bridge = bridge ?? NativeBridgeService(),
        _storage = storage ?? SettingsStorage() {
    _resetPointIndex();
  }

  ClickConfiguration get configuration => _configuration;
  ClickerStatus get status => _status;
  int get clickCount => _clickCount;
  int get completedLoops => _completedLoops;
  int get elapsedSeconds => _elapsedSeconds;
  int get currentPointIndex => _currentPointIndex;
  DateTime? get startedAt => _startedAt;
  bool get accessibilityGranted => _accessibilityGranted;
  bool get overlayGranted => _overlayGranted;
  bool get overlayVisible => _overlayVisible;
  bool get pickerActive => _pickerActive;
  bool get isInitializing => _isInitializing;
  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;

  bool get isRunning => _status == ClickerStatus.running;
  bool get isPaused => _status == ClickerStatus.paused;
  bool get isSessionActive => isRunning || isPaused;
  bool get isUltraFastInterval =>
      AppValidators.isUltraFastInterval(_configuration.intervalMs);

  List<ClickPoint> enabledPoints() => _configuration.enabledPoints;

  Future<void> initialize() async {
    _isInitializing = true;
    _safeNotify();

    try {
      final saved = await _storage.loadConfiguration();
      if (saved != null) {
        _configuration = saved;
        _resetPointIndex();
      }

      await syncWithNative();

      await _bridgeSub?.cancel();
      _bridgeSub = _bridge.bridgeEvents().listen(
        _handleBridgeEvent,
        onError: (_) {},
      );
    } finally {
      _isInitializing = false;
      _safeNotify();
    }
  }

  /// Re-syncs permissions, clicker runtime snapshot, and overlay/picker visibility from Android.
  Future<void> syncWithNative() async {
    await refreshPermissions();
    final runtime = await _bridge.getRuntimeState();
    _applyRuntimeSnapshot(runtime);
    _overlayVisible = await _bridge.isOverlayVisible();
    _pickerActive = await _bridge.isPickerActive();
    _safeNotify();
  }

  Future<void> refreshPermissions() async {
    final accessibility = await _bridge.checkAccessibility();
    final overlay = await _bridge.checkOverlayPermission();
    _accessibilityGranted = accessibility;
    _overlayGranted = overlay;

    if (!_accessibilityGranted && isSessionActive) {
      _status = ClickerStatus.stopped;
      _stopElapsedTimer();
      _errorMessage = 'Accessibility Service disconnected. Session stopped.';
    } else if (_accessibilityGranted &&
        _errorMessage != null &&
        _errorMessage!.contains('Accessibility')) {
      _errorMessage = null;
    }

    if (!_overlayGranted && (_overlayVisible || _pickerActive)) {
      _overlayVisible = false;
      _pickerActive = false;
    } else if (_overlayGranted &&
        _errorMessage != null &&
        _errorMessage!.contains('Display over other apps')) {
      _errorMessage = null;
    }
    _safeNotify();
  }

  Future<bool> openAccessibilitySettings() async {
    final opened = await _bridge.openAccessibilitySettings();
    if (!opened) {
      _errorMessage = 'Unable to open Android Accessibility Settings on this device.';
      _safeNotify();
    }
    return opened;
  }

  Future<bool> openOverlaySettings() async {
    final opened = await _bridge.openOverlaySettings();
    if (!opened) {
      _errorMessage = 'Unable to open Android Overlay Settings on this device.';
      _safeNotify();
    }
    return opened;
  }

  Future<bool> showOverlay() async {
    if (_isBusy) return false;
    _isBusy = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await refreshPermissions();
      if (!_overlayGranted) {
        _errorMessage =
            'Display over other apps permission is required to show the floating bar. Enable it in Android Settings first.';
        return false;
      }

      final result = await _bridge.showOverlay(_configuration);
      if (!result.success) {
        _errorMessage = result.message ?? 'Unable to display floating overlay.';
        return false;
      }

      _overlayVisible = true;
      _infoMessage = 'Floating bar is active. You can minimize the app and control clicks over other apps.';
      return true;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<bool> hideOverlay() async {
    if (_isBusy) return false;
    _isBusy = true;
    _safeNotify();
    try {
      await _bridge.hideOverlay();
      _overlayVisible = false;
      _pickerActive = false;
      return true;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<bool> toggleOverlay() => _overlayVisible ? hideOverlay() : showOverlay();

  Future<bool> startPointPicker() async {
    if (_isBusy) return false;
    if (!_guardEditable()) return false;

    _isBusy = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await refreshPermissions();
      if (!_overlayGranted) {
        _errorMessage =
            'Display over other apps permission is required to pick coordinates on screen.';
        return false;
      }

      if (_configuration.points.length >= AppConstants.maxClickPoints) {
        _errorMessage = 'Maximum of ${AppConstants.maxClickPoints} click points reached.';
        return false;
      }

      final result = await _bridge.startPointPicker();
      if (!result.success) {
        _errorMessage = result.message ?? 'Unable to start floating coordinate picker.';
        return false;
      }

      _pickerActive = true;
      _infoMessage = 'Drag the floating crosshair over your target and tap ✓ to save the coordinate.';
      return true;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<bool> cancelPointPicker() async {
    if (_isBusy) return false;
    _isBusy = true;
    _safeNotify();
    try {
      await _bridge.cancelPointPicker();
      _pickerActive = false;
      return true;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<bool> start() async {
    if (_isBusy || _status == ClickerStatus.running) {
      return false;
    }

    if (_status == ClickerStatus.paused) {
      return resume();
    }

    if (!_configuration.hasEnabledPoints) {
      _status = ClickerStatus.error;
      _errorMessage = 'Enable at least one click point before starting.';
      _safeNotify();
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await refreshPermissions();
      if (!_accessibilityGranted) {
        _status = ClickerStatus.error;
        _errorMessage =
            'Accessibility Service is disabled. Enable Auto Clicker in Android Accessibility Settings first.';
        return false;
      }

      if (_pickerActive) {
        await _bridge.cancelPointPicker();
        _pickerActive = false;
      }

      final result = await _bridge.startClicker(_configuration);
      if (!result.success) {
        _status = ClickerStatus.error;
        _errorMessage = result.message ?? 'Failed to start native clicker.';
        return false;
      }

      _status = ClickerStatus.running;
      _clickCount = 0;
      _completedLoops = 0;
      _elapsedSeconds = 0;
      _currentPointIndex = 0;
      _startedAt = DateTime.now();
      _errorMessage = null;
      _startElapsedTimer();
      return true;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<bool> pause() async {
    if (_isBusy || _status != ClickerStatus.running) {
      return false;
    }
    _isBusy = true;
    _safeNotify();
    try {
      final ok = await _bridge.pauseClicker();
      if (!ok) {
        _errorMessage = 'Unable to pause native clicker service.';
        return false;
      }
      _status = ClickerStatus.paused;
      _stopElapsedTimer();
      return true;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<bool> resume() async {
    if (_isBusy || _status != ClickerStatus.paused) {
      return false;
    }
    _isBusy = true;
    _safeNotify();
    try {
      final ok = await _bridge.resumeClicker();
      if (!ok) {
        _errorMessage = 'Unable to resume native clicker service.';
        return false;
      }
      _status = ClickerStatus.running;
      _errorMessage = null;
      _startElapsedTimer();
      return true;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<bool> stop() async {
    if (_isBusy) {
      return false;
    }
    _isBusy = true;
    _safeNotify();
    try {
      await _bridge.stopClicker();
      _status = ClickerStatus.stopped;
      _clickCount = 0;
      _completedLoops = 0;
      _elapsedSeconds = 0;
      _currentPointIndex = 0;
      _errorMessage = null;
      _stopElapsedTimer();
      return true;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  /// Atomically validates, saves, and syncs timing and loop settings in a single write/IPC cycle.
  Future<bool> updateSettings({
    required int intervalMs,
    required int pointDelayMs,
    required bool useCustomDelay,
    required LoopMode loopMode,
    required int loopCount,
  }) async {
    if (!_guardEditable()) return false;
    if (!AppValidators.isValidInterval(intervalMs)) {
      _errorMessage =
          'Interval must be between ${AppConstants.minIntervalMs} and ${AppConstants.maxIntervalMs} ms.';
      _safeNotify();
      return false;
    }
    if (!AppValidators.isValidDelay(pointDelayMs)) {
      _errorMessage =
          'Point delay must be between ${AppConstants.minPointDelayMs} and ${AppConstants.maxPointDelayMs} ms.';
      _safeNotify();
      return false;
    }
    if (loopMode == LoopMode.finite && !AppValidators.isValidLoopCount(loopCount)) {
      _errorMessage =
          'Loop count must be between ${AppConstants.minLoopCount} and ${AppConstants.maxCustomLoopCount}.';
      _safeNotify();
      return false;
    }

    return _commitConfiguration(
      _configuration.copyWith(
        intervalMs: intervalMs,
        pointDelayMs: pointDelayMs,
        useCustomDelay: useCustomDelay,
        loopMode: loopMode,
        infiniteLoop: loopMode == LoopMode.unlimited,
        loopCount: loopCount,
      ),
    );
  }

  Future<bool> updateTiming({
    required int intervalMs,
    required int pointDelayMs,
    bool? useCustomDelay,
  }) async {
    if (!_guardEditable()) return false;
    if (!AppValidators.isValidInterval(intervalMs)) {
      _errorMessage =
          'Interval must be between ${AppConstants.minIntervalMs} and ${AppConstants.maxIntervalMs} ms.';
      _safeNotify();
      return false;
    }
    if (!AppValidators.isValidDelay(pointDelayMs)) {
      _errorMessage =
          'Point delay must be between ${AppConstants.minPointDelayMs} and ${AppConstants.maxPointDelayMs} ms.';
      _safeNotify();
      return false;
    }

    return _commitConfiguration(
      _configuration.copyWith(
        intervalMs: intervalMs,
        pointDelayMs: pointDelayMs,
        useCustomDelay: useCustomDelay ?? _configuration.useCustomDelay,
      ),
    );
  }

  Future<bool> updateLoop({
    required LoopMode loopMode,
    int? loopCount,
  }) async {
    if (!_guardEditable()) return false;
    final effectiveCount = loopCount ?? _configuration.loopCount;
    if (loopMode == LoopMode.finite && !AppValidators.isValidLoopCount(effectiveCount)) {
      _errorMessage =
          'Loop count must be between ${AppConstants.minLoopCount} and ${AppConstants.maxCustomLoopCount}.';
      _safeNotify();
      return false;
    }

    return _commitConfiguration(
      _configuration.copyWith(
        loopMode: loopMode,
        infiniteLoop: loopMode == LoopMode.unlimited,
        loopCount: effectiveCount,
      ),
    );
  }

  Future<bool> addPoint(ClickPoint point) async {
    if (!_guardEditable()) return false;
    if (_configuration.points.length >= AppConstants.maxClickPoints) {
      _errorMessage = 'Maximum of ${AppConstants.maxClickPoints} click points reached.';
      _safeNotify();
      return false;
    }

    final updated = [..._configuration.points, point];
    return _commitConfiguration(_configuration.copyWith(points: updated));
  }

  Future<bool> updatePoint(String id, ClickPoint updatedPoint) async {
    if (!_guardEditable()) return false;
    final index = _configuration.points.indexWhere((p) => p.id == id);
    if (index < 0) return false;

    final updated = List<ClickPoint>.from(_configuration.points);
    updated[index] = updatedPoint.copyWith(id: id);
    return _commitConfiguration(_configuration.copyWith(points: updated));
  }

  Future<bool> togglePoint(String id, bool enabled) async {
    if (!_guardEditable()) return false;
    final index = _configuration.points.indexWhere((p) => p.id == id);
    if (index < 0) return false;

    final updated = List<ClickPoint>.from(_configuration.points);
    updated[index] = updated[index].copyWith(enabled: enabled);
    return _commitConfiguration(_configuration.copyWith(points: updated));
  }

  Future<bool> removePoint(String id) async {
    if (!_guardEditable()) return false;
    if (_configuration.points.length <= 1) {
      _errorMessage = 'At least one click point must remain configured.';
      _safeNotify();
      return false;
    }

    final updated = _configuration.points.where((p) => p.id != id).toList();
    if (updated.length == _configuration.points.length) return false;
    return _commitConfiguration(_configuration.copyWith(points: updated));
  }

  Future<bool> resetToDefaults() async {
    if (!_guardEditable()) return false;
    return _commitConfiguration(ClickConfiguration.defaults());
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      _safeNotify();
    }
  }

  void clearInfo() {
    if (_infoMessage != null) {
      _infoMessage = null;
      _safeNotify();
    }
  }

  String statusLabel() {
    switch (_status) {
      case ClickerStatus.idle:
        return 'Ready';
      case ClickerStatus.running:
        return 'Running';
      case ClickerStatus.paused:
        return 'Paused';
      case ClickerStatus.stopped:
        return 'Stopped';
      case ClickerStatus.error:
        return 'Error';
    }
  }

  String overlayStatusLabel() {
    if (_pickerActive) return 'Picking Target';
    if (_overlayVisible) return 'Active';
    return 'Hidden';
  }

  String formatElapsed() {
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String currentPointDisplay() {
    final active = enabledPoints();
    if (active.isEmpty) return '0 / 0';
    final safeIdx = _currentPointIndex.clamp(0, active.length - 1);
    return '${safeIdx + 1} / ${active.length}';
  }

  String loopProgressDisplay() {
    if (_configuration.infiniteLoop) {
      return '$_completedLoops / Unlimited';
    }
    return '$_completedLoops / ${_configuration.loopCount}';
  }

  bool _guardEditable() {
    if (isSessionActive) {
      _errorMessage = 'Stop the active click session before editing configuration.';
      _safeNotify();
      return false;
    }
    return true;
  }

  Future<bool> _commitConfiguration(ClickConfiguration nextConfig) async {
    _configuration = nextConfig;
    _errorMessage = null;
    _resetPointIndex();
    await _storage.saveConfiguration(nextConfig);
    if (_overlayVisible) {
      await _bridge.syncOverlayConfig(nextConfig);
    }
    _safeNotify();
    return true;
  }

  void _handleBridgeEvent(NativeBridgeEvent event) {
    switch (event) {
      case RuntimeStateBridgeEvent(:final snapshot):
        _applyRuntimeSnapshot(snapshot);
      case OverlayStateBridgeEvent(
          :final overlayVisible,
          :final pickerActive,
          :final lastError,
        ):
        _overlayVisible = overlayVisible;
        _pickerActive = pickerActive;
        if (lastError != null && lastError.isNotEmpty) {
          _errorMessage = lastError;
        }
        _safeNotify();
      case PointPickedBridgeEvent(:final x, :final y):
        unawaited(_handlePickedPoint(x, y));
    }
  }

  Future<void> _handlePickedPoint(int x, int y) async {
    _pickerActive = false;
    if (!AppValidators.isValidCoordinate(x) || !AppValidators.isValidCoordinate(y)) {
      _errorMessage = 'Ignored invalid coordinate ($x, $y) from floating picker.';
      _safeNotify();
      return;
    }
    if (isSessionActive) {
      _errorMessage = 'Stop the active click session before adding picked points.';
      _safeNotify();
      return;
    }
    final nextLabel = 'Point ${_configuration.points.length + 1}';
    final added = await addPoint(
      ClickPoint(
        label: nextLabel,
        x: x,
        y: y,
        delayMs: _configuration.pointDelayMs,
        enabled: true,
      ),
    );
    if (added) {
      _infoMessage = 'Added $nextLabel at ($x, $y) from floating picker.';
      _safeNotify();
    }
  }

  void _applyRuntimeSnapshot(NativeRuntimeSnapshot snapshot) {
    _status = snapshot.status;
    _clickCount = snapshot.clickCount;
    _completedLoops = snapshot.completedLoops;
    _currentPointIndex = snapshot.currentPointIndex;
    if (snapshot.lastError != null && snapshot.lastError!.isNotEmpty) {
      _errorMessage = snapshot.lastError;
    }

    if (_status == ClickerStatus.running) {
      _startElapsedTimer();
    } else {
      _stopElapsedTimer();
      // Preserve elapsed time after a natural finite-loop completion; reset when counters are zeroed.
      if (_status == ClickerStatus.idle ||
          (_status == ClickerStatus.stopped && _clickCount == 0 && _completedLoops == 0)) {
        _elapsedSeconds = 0;
      }
    }
    _safeNotify();
  }

  void _resetPointIndex() {
    final active = _configuration.enabledPoints;
    _currentPointIndex = active.isEmpty ? 0 : 0;
  }

  void _startElapsedTimer() {
    if (_elapsedTimer != null) return;
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsedSeconds += 1;
      _safeNotify();
    });
  }

  void _stopElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopElapsedTimer();
    _bridgeSub?.cancel();
    _bridgeSub = null;
    super.dispose();
  }
}
