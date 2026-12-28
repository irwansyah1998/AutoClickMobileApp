import 'package:autoclickmobileapp/core/constants/app_constants.dart';
import 'package:autoclickmobileapp/core/utils/validators.dart';
import 'package:autoclickmobileapp/data/models/click_point.dart';

enum LoopMode { unlimited, finite }

class ClickConfiguration {
  final int intervalMs;
  final int pointDelayMs;
  final LoopMode loopMode;
  final int loopCount;
  final List<ClickPoint> points;
  final bool infiniteLoop;
  final bool useCustomDelay;

  ClickConfiguration({
    required this.intervalMs,
    required this.pointDelayMs,
    required LoopMode loopMode,
    this.loopCount = 1,
    List<ClickPoint> points = const [],
    bool infiniteLoop = false,
    this.useCustomDelay = false,
  })  : infiniteLoop = infiniteLoop || loopMode == LoopMode.unlimited,
        loopMode = (infiniteLoop || loopMode == LoopMode.unlimited)
            ? LoopMode.unlimited
            : LoopMode.finite,
        points = List<ClickPoint>.unmodifiable(points) {
    if (!AppValidators.isValidInterval(intervalMs)) {
      throw ArgumentError.value(
        intervalMs,
        'intervalMs',
        'Interval must be between ${AppConstants.minIntervalMs} and ${AppConstants.maxIntervalMs} ms',
      );
    }
    if (!AppValidators.isValidDelay(pointDelayMs)) {
      throw ArgumentError.value(
        pointDelayMs,
        'pointDelayMs',
        'Delay must be between ${AppConstants.minPointDelayMs} and ${AppConstants.maxPointDelayMs} ms',
      );
    }
    if (!AppValidators.isValidPointCount(this.points.length)) {
      throw ArgumentError.value(
        points,
        'points',
        'Between 1 and ${AppConstants.maxClickPoints} click points are required',
      );
    }
    if (!this.infiniteLoop && !AppValidators.isValidLoopCount(loopCount)) {
      throw ArgumentError.value(
        loopCount,
        'loopCount',
        'Loop count must be between ${AppConstants.minLoopCount} and ${AppConstants.maxCustomLoopCount}',
      );
    }
  }

  factory ClickConfiguration.defaults() {
    return ClickConfiguration(
      intervalMs: AppConstants.defaultIntervalMs,
      pointDelayMs: AppConstants.defaultPointDelayMs,
      loopMode: LoopMode.unlimited,
      loopCount: AppConstants.defaultLoopCount,
      infiniteLoop: true,
      useCustomDelay: false,
      points: [
        ClickPoint(label: 'Point 1', x: 500, y: 800, enabled: true, delayMs: 50),
        ClickPoint(label: 'Point 2', x: 700, y: 900, enabled: true, delayMs: 50),
        ClickPoint(label: 'Point 3', x: 400, y: 1200, enabled: true, delayMs: 50),
      ],
    );
  }

  List<ClickPoint> get enabledPoints =>
      points.where((point) => point.enabled).toList(growable: false);

  bool get hasEnabledPoints => points.any((point) => point.enabled);

  bool get isValid {
    if (!AppValidators.isValidInterval(intervalMs)) return false;
    if (!AppValidators.isValidDelay(pointDelayMs)) return false;
    if (!AppValidators.isValidPointCount(points.length)) return false;
    if (!infiniteLoop) {
      return AppValidators.isValidLoopCount(loopCount);
    }
    return true;
  }

  int get remainingLoops {
    if (infiniteLoop || loopMode == LoopMode.unlimited) return -1;
    return loopCount;
  }

  ClickConfiguration copyWith({
    int? intervalMs,
    int? pointDelayMs,
    LoopMode? loopMode,
    int? loopCount,
    List<ClickPoint>? points,
    bool? infiniteLoop,
    bool? useCustomDelay,
  }) {
    final nextMode = loopMode ??
        (infiniteLoop != null
            ? (infiniteLoop ? LoopMode.unlimited : LoopMode.finite)
            : this.loopMode);
    final nextInfinite = infiniteLoop ?? (nextMode == LoopMode.unlimited);

    return ClickConfiguration(
      intervalMs: intervalMs ?? this.intervalMs,
      pointDelayMs: pointDelayMs ?? this.pointDelayMs,
      loopMode: nextMode,
      loopCount: loopCount ?? this.loopCount,
      points: points ?? this.points,
      infiniteLoop: nextInfinite,
      useCustomDelay: useCustomDelay ?? this.useCustomDelay,
    );
  }

  Map<String, dynamic> toJson() => {
        'intervalMs': intervalMs,
        'pointDelayMs': pointDelayMs,
        'loopMode': loopMode.name,
        'loopCount': loopCount,
        'infiniteLoop': infiniteLoop,
        'useCustomDelay': useCustomDelay,
        'points': points.map((point) => point.toJson()).toList(),
      };

  Map<String, dynamic> toNativePayload() => toJson();

  factory ClickConfiguration.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['points'] as List<dynamic>? ?? <dynamic>[];
    final items = rawPoints
        .whereType<Map>()
        .map((e) => ClickPoint.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final parsedMode = LoopMode.values.firstWhere(
      (mode) => mode.name == (json['loopMode'] as String? ?? 'unlimited'),
      orElse: () => LoopMode.unlimited,
    );
    final parsedInfinite = json['infiniteLoop'] as bool? ??
        (parsedMode == LoopMode.unlimited);

    return ClickConfiguration(
      intervalMs: (json['intervalMs'] as num?)?.toInt() ?? AppConstants.defaultIntervalMs,
      pointDelayMs: (json['pointDelayMs'] as num?)?.toInt() ?? AppConstants.defaultPointDelayMs,
      loopMode: parsedMode,
      loopCount: (json['loopCount'] as num?)?.toInt() ?? AppConstants.defaultLoopCount,
      points: items,
      infiniteLoop: parsedInfinite,
      useCustomDelay: json['useCustomDelay'] as bool? ?? false,
    );
  }
}
