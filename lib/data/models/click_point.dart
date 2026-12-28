import 'package:autoclickmobileapp/core/constants/app_constants.dart';
import 'package:autoclickmobileapp/core/utils/validators.dart';

class ClickPoint {
  static int _sequence = 0;

  static String _generateId() {
    _sequence += 1;
    return 'pt_${DateTime.now().microsecondsSinceEpoch}_$_sequence';
  }

  final int x;
  final int y;
  final bool enabled;
  final int delayMs;
  final String id;
  final String label;

  ClickPoint({
    required this.x,
    required this.y,
    this.enabled = true,
    this.delayMs = 0,
    String? id,
    String? label,
  })  : id = (id != null && id.trim().isNotEmpty) ? id.trim() : _generateId(),
        label = (label != null && label.trim().isNotEmpty) ? label.trim() : 'Point' {
    if (!AppValidators.isValidCoordinate(x)) {
      throw ArgumentError.value(
        x,
        'x',
        'X coordinate must be between 0 and ${AppConstants.maxCoordinate}',
      );
    }
    if (!AppValidators.isValidCoordinate(y)) {
      throw ArgumentError.value(
        y,
        'y',
        'Y coordinate must be between 0 and ${AppConstants.maxCoordinate}',
      );
    }
    if (!AppValidators.isValidDelay(delayMs)) {
      throw ArgumentError.value(
        delayMs,
        'delayMs',
        'Delay must be between ${AppConstants.minPointDelayMs} and ${AppConstants.maxPointDelayMs} ms',
      );
    }
  }

  ClickPoint copyWith({
    int? x,
    int? y,
    bool? enabled,
    int? delayMs,
    String? id,
    String? label,
  }) {
    return ClickPoint(
      x: x ?? this.x,
      y: y ?? this.y,
      enabled: enabled ?? this.enabled,
      delayMs: delayMs ?? this.delayMs,
      id: id ?? this.id,
      label: label ?? this.label,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'x': x,
        'y': y,
        'enabled': enabled,
        'delayMs': delayMs,
      };

  factory ClickPoint.fromJson(Map<String, dynamic> json) {
    return ClickPoint(
      id: json['id'] as String?,
      label: json['label'] as String?,
      x: (json['x'] as num?)?.toInt() ?? 0,
      y: (json['y'] as num?)?.toInt() ?? 0,
      enabled: json['enabled'] as bool? ?? true,
      delayMs: (json['delayMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ClickPoint &&
        other.id == id &&
        other.label == label &&
        other.x == x &&
        other.y == y &&
        other.enabled == enabled &&
        other.delayMs == delayMs;
  }

  @override
  int get hashCode => Object.hash(id, label, x, y, enabled, delayMs);
}
