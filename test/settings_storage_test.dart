import 'package:autoclickmobileapp/data/models/click_configuration.dart';
import 'package:autoclickmobileapp/data/storage/settings_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SettingsStorage', () {
    test('saves and loads configuration roundtrip', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SettingsStorage();
      final config = ClickConfiguration.defaults().copyWith(
        intervalMs: 320,
        pointDelayMs: 75,
        loopMode: LoopMode.finite,
        loopCount: 12,
      );

      await storage.saveConfiguration(config);
      final loaded = await storage.loadConfiguration();

      expect(loaded, isNotNull);
      expect(loaded!.intervalMs, equals(320));
      expect(loaded.pointDelayMs, equals(75));
      expect(loaded.loopMode, equals(LoopMode.finite));
      expect(loaded.loopCount, equals(12));
      expect(loaded.points.length, equals(3));
    });

    test('returns null safely when stored JSON is malformed or invalid', () async {
      SharedPreferences.setMockInitialValues({
        'autoclick_config': '{not-valid-json',
      });
      final storage = SettingsStorage();
      expect(await storage.loadConfiguration(), isNull);

      SharedPreferences.setMockInitialValues({
        'autoclick_config': '{"intervalMs": 0, "pointDelayMs": 10, "points": []}',
      });
      expect(await storage.loadConfiguration(), isNull);
    });

    test('clears configuration cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SettingsStorage();

      await storage.saveConfiguration(ClickConfiguration.defaults());
      expect(await storage.loadConfiguration(), isNotNull);

      await storage.clearConfiguration();
      expect(await storage.loadConfiguration(), isNull);
    });
  });
}
