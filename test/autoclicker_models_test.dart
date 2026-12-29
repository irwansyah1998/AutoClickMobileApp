import 'package:autoclickmobileapp/core/constants/app_constants.dart';
import 'package:autoclickmobileapp/core/utils/validators.dart';
import 'package:autoclickmobileapp/data/models/click_configuration.dart';
import 'package:autoclickmobileapp/data/models/click_point.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ClickPoint', () {
    test('creates a valid click point with unique generated ids', () {
      final pointA = ClickPoint(x: 500, y: 800, enabled: true, delayMs: 50);
      final pointB = ClickPoint(x: 500, y: 800, enabled: true, delayMs: 50);

      expect(pointA.x, equals(500));
      expect(pointA.y, equals(800));
      expect(pointA.enabled, isTrue);
      expect(pointA.delayMs, equals(50));
      expect(pointA.id, isNotEmpty);
      expect(pointA.id, isNot(equals(pointB.id)));
    });

    test('rejects invalid coordinates and out-of-range delays', () {
      expect(() => ClickPoint(x: -1, y: 100), throwsArgumentError);
      expect(() => ClickPoint(x: 100, y: -1), throwsArgumentError);
      expect(
        () => ClickPoint(x: AppConstants.maxCoordinate + 1, y: 100),
        throwsArgumentError,
      );
      expect(() => ClickPoint(x: 100, y: 100, delayMs: -1), throwsArgumentError);
      expect(
        () => ClickPoint(x: 100, y: 100, delayMs: AppConstants.maxPointDelayMs + 1),
        throwsArgumentError,
      );
    });

    test('serializes and deserializes cleanly', () {
      final original = ClickPoint(
        id: 'pt-1',
        label: 'Claim Button',
        x: 320,
        y: 640,
        enabled: false,
        delayMs: 120,
      );
      final roundtrip = ClickPoint.fromJson(original.toJson());
      expect(roundtrip, equals(original));
    });
  });

  group('ClickConfiguration', () {
    test('normalizes unlimited loop mode and protects immutability', () {
      final mutablePoints = [
        ClickPoint(x: 100, y: 100, enabled: true),
        ClickPoint(x: 200, y: 200, enabled: false),
      ];
      final config = ClickConfiguration(
        intervalMs: 100,
        pointDelayMs: 25,
        loopMode: LoopMode.unlimited,
        loopCount: 10,
        points: mutablePoints,
      );

      expect(config.isValid, isTrue);
      expect(config.infiniteLoop, isTrue);
      expect(config.remainingLoops, equals(-1));
      expect(config.enabledPoints.length, equals(1));
      expect(config.hasEnabledPoints, isTrue);
      expect(() => config.points.add(ClickPoint(x: 1, y: 1)), throwsUnsupportedError);
    });

    test('transitions cleanly from unlimited to finite via copyWith', () {
      final unlimited = ClickConfiguration.defaults();
      final finite = unlimited.copyWith(loopMode: LoopMode.finite, loopCount: 25);

      expect(finite.loopMode, equals(LoopMode.finite));
      expect(finite.infiniteLoop, isFalse);
      expect(finite.remainingLoops, equals(25));
    });

    test('rejects invalid interval, empty points, excess points, and invalid finite loop', () {
      expect(
        () => ClickConfiguration(
          intervalMs: 0,
          pointDelayMs: 25,
          loopMode: LoopMode.unlimited,
          points: [ClickPoint(x: 100, y: 100)],
        ),
        throwsArgumentError,
      );
      expect(
        () => ClickConfiguration(
          intervalMs: 100,
          pointDelayMs: 25,
          loopMode: LoopMode.unlimited,
          points: const [],
        ),
        throwsArgumentError,
      );
      expect(
        () => ClickConfiguration(
          intervalMs: 100,
          pointDelayMs: 25,
          loopMode: LoopMode.finite,
          loopCount: 0,
          points: [ClickPoint(x: 100, y: 100)],
        ),
        throwsArgumentError,
      );
      expect(
        () => ClickConfiguration(
          intervalMs: 100,
          pointDelayMs: 25,
          loopMode: LoopMode.unlimited,
          points: List.generate(
            AppConstants.maxClickPoints + 1,
            (i) => ClickPoint(x: i, y: i),
          ),
        ),
        throwsArgumentError,
      );
    });

    test('produces consistent JSON and native payload roundtrip', () {
      final original = ClickConfiguration.defaults().copyWith(
        intervalMs: 250,
        pointDelayMs: 40,
        loopMode: LoopMode.finite,
        loopCount: 15,
        useCustomDelay: true,
      );
      final payload = original.toNativePayload();
      final decoded = ClickConfiguration.fromJson(payload);

      expect(decoded.intervalMs, equals(250));
      expect(decoded.pointDelayMs, equals(40));
      expect(decoded.loopMode, equals(LoopMode.finite));
      expect(decoded.infiniteLoop, isFalse);
      expect(decoded.loopCount, equals(15));
      expect(decoded.useCustomDelay, isTrue);
      expect(decoded.points.length, equals(original.points.length));
    });
  });

  group('Validators', () {
    test('validates positive durations and range parsing', () {
      expect(AppValidators.isPositiveInteger(100), isTrue);
      expect(AppValidators.isPositiveInteger(1), isTrue);
      expect(AppValidators.isPositiveInteger(0), isFalse);
      expect(AppValidators.isPositiveInteger(-5), isFalse);
      expect(AppValidators.isUltraFastInterval(20), isTrue);
      expect(AppValidators.isUltraFastInterval(50), isFalse);
      expect(AppValidators.parseIntInRange(' 150 ', 1, 1000), equals(150));
      expect(AppValidators.parseIntInRange('abc', 1, 1000), isNull);
      expect(AppValidators.parseIntInRange('0', 1, 1000), isNull);
    });
  });
}
