import 'package:autoclickmobileapp/core/constants/app_constants.dart';

class AppValidators {
  static bool isPositiveInteger(int value) => value > 0;

  static bool isNonNegativeInteger(int value) => value >= 0;

  static bool isValidCoordinate(int value) =>
      value >= 0 && value <= AppConstants.maxCoordinate;

  static bool isValidInterval(int value) =>
      value >= AppConstants.minIntervalMs && value <= AppConstants.maxIntervalMs;

  static bool isValidDelay(int value) =>
      value >= AppConstants.minPointDelayMs && value <= AppConstants.maxPointDelayMs;

  static bool isValidLoopCount(int value) =>
      value >= AppConstants.minLoopCount && value <= AppConstants.maxCustomLoopCount;

  static bool isValidPointCount(int count) =>
      count >= 1 && count <= AppConstants.maxClickPoints;

  static bool isUltraFastInterval(int value) =>
      value < AppConstants.recommendedMinIntervalMs;

  static int? parseIntInRange(String raw, int min, int max) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < min || parsed > max) {
      return null;
    }
    return parsed;
  }
}
