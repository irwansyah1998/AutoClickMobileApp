class AppConstants {
  static const String appName = 'Auto Clicker';
  static const String nativeMethodChannel = 'autoclickmobileapp/native';
  static const String nativeEventChannel = 'autoclickmobileapp/events';

  static const int defaultIntervalMs = 100;
  static const int defaultPointDelayMs = 50;
  static const int defaultLoopCount = 100;
  static const int recommendedMinIntervalMs = 50;

  static const int minIntervalMs = 1;
  static const int maxIntervalMs = 60 * 1000;
  static const int minPointDelayMs = 0;
  static const int maxPointDelayMs = 60 * 1000;
  static const int minLoopCount = 1;
  static const int maxCustomLoopCount = 100000;
  static const int maxClickPoints = 50;
  static const int maxCoordinate = 10000;
}
