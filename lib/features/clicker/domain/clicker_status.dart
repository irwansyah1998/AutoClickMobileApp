enum ClickerStatus {
  idle,
  running,
  paused,
  stopped,
  error,
}

extension ClickerStatusParsing on ClickerStatus {
  static ClickerStatus fromWire(String? value) {
    switch (value) {
      case 'running':
        return ClickerStatus.running;
      case 'paused':
        return ClickerStatus.paused;
      case 'stopped':
        return ClickerStatus.stopped;
      case 'error':
        return ClickerStatus.error;
      case 'idle':
      default:
        return ClickerStatus.idle;
    }
  }
}

class NativeRuntimeSnapshot {
  final ClickerStatus status;
  final int clickCount;
  final int completedLoops;
  final int currentPointIndex;
  final String? lastError;

  const NativeRuntimeSnapshot({
    this.status = ClickerStatus.idle,
    this.clickCount = 0,
    this.completedLoops = 0,
    this.currentPointIndex = 0,
    this.lastError,
  });

  factory NativeRuntimeSnapshot.fromMap(Map<Object?, Object?> map) {
    return NativeRuntimeSnapshot(
      status: ClickerStatusParsing.fromWire(map['status'] as String?),
      clickCount: (map['clickCount'] as num?)?.toInt() ?? 0,
      completedLoops: (map['completedLoops'] as num?)?.toInt() ?? 0,
      currentPointIndex: (map['currentPointIndex'] as num?)?.toInt() ?? 0,
      lastError: map['lastError'] as String?,
    );
  }
}

sealed class NativeBridgeEvent {
  const NativeBridgeEvent();

  static NativeBridgeEvent? fromMap(Map<Object?, Object?> map) {
    final type = map['eventType'] as String? ?? 'runtimeState';
    switch (type) {
      case 'pointPicked':
        final x = (map['x'] as num?)?.toInt();
        final y = (map['y'] as num?)?.toInt();
        if (x == null || y == null) return null;
        return PointPickedBridgeEvent(x: x, y: y);
      case 'overlayState':
        return OverlayStateBridgeEvent(
          overlayVisible: map['overlayVisible'] as bool? ?? false,
          pickerActive: map['pickerActive'] as bool? ?? false,
          lastError: map['lastError'] as String?,
        );
      case 'runtimeState':
      default:
        return RuntimeStateBridgeEvent(NativeRuntimeSnapshot.fromMap(map));
    }
  }
}

class RuntimeStateBridgeEvent extends NativeBridgeEvent {
  final NativeRuntimeSnapshot snapshot;

  const RuntimeStateBridgeEvent(this.snapshot);
}

class OverlayStateBridgeEvent extends NativeBridgeEvent {
  final bool overlayVisible;
  final bool pickerActive;
  final String? lastError;

  const OverlayStateBridgeEvent({
    required this.overlayVisible,
    required this.pickerActive,
    this.lastError,
  });
}

class PointPickedBridgeEvent extends NativeBridgeEvent {
  final int x;
  final int y;

  const PointPickedBridgeEvent({
    required this.x,
    required this.y,
  });
}
