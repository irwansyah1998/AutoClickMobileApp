import 'package:autoclickmobileapp/core/theme/colors.dart';
import 'package:autoclickmobileapp/core/theme/dimensions.dart';
import 'package:autoclickmobileapp/core/theme/typography.dart';
import 'package:autoclickmobileapp/data/storage/settings_storage.dart';
import 'package:autoclickmobileapp/features/clicker/presentation/clicker_view_model.dart';
import 'package:autoclickmobileapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'clicker_view_model_test.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('6-Pillar Design System Tokens', () {
    test('enforces strict 4pt/8pt spacing grid and >= 48dp touch targets', () {
      const tokens = [
        AppSpacing.xxs,
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.xxl,
      ];
      for (final spacing in tokens) {
        expect(spacing % 4, equals(0), reason: 'Spacing $spacing must sit on 4pt grid');
      }
      expect(AppTouchTargets.minTarget, greaterThanOrEqualTo(48));
      expect(AppTouchTargets.secondaryButtonHeight, greaterThanOrEqualTo(48));
      expect(AppTouchTargets.primaryButtonHeight, greaterThanOrEqualTo(52));
    });

    test('enforces modular type scale with tabular numerals for metrics and mono', () {
      expect(AppTypography.display.fontSize!, greaterThan(AppTypography.title.fontSize!));
      expect(AppTypography.title.fontSize!, greaterThan(AppTypography.heading.fontSize!));
      expect(AppTypography.heading.fontSize!, greaterThan(AppTypography.body.fontSize!));
      expect(AppTypography.body.fontSize!, greaterThan(AppTypography.caption.fontSize!));

      expect(AppTypography.metric.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(AppTypography.mono.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(AppTypography.body.height, isNotNull);
    });

    test('provides paired semantic tones with distinct canvas, surface, and elevated layers', () {
      expect(AppColors.canvas, isNot(equals(AppColors.surface)));
      expect(AppColors.surface, isNot(equals(AppColors.surfaceElevated)));
      expect(AppColors.successTone.foreground, equals(AppColors.success));
      expect(AppColors.warningTone.foreground, equals(AppColors.warning));
      expect(AppColors.errorTone.foreground, equals(AppColors.error));
      expect(AppColors.infoTone.foreground, equals(AppColors.info));
    });
  });

  group('Thumb Zone & Reduced-Motion Micro-Interactions', () {
    testWidgets('keeps primary controls anchored in bottom thumb zone while body scrolls', (
      WidgetTester tester,
    ) async {
      final bridge = FakeNativeBridgeClient(accessibilityGranted: true, overlayGranted: true);
      final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await tester.pumpWidget(AutoClickApp(viewModel: vm));
      await tester.pumpAndSettle();

      final dockFinder = find.byKey(const Key('thumb_zone_dock'));
      expect(dockFinder, findsOneWidget);

      final initialDockRect = tester.getRect(dockFinder);
      final screenSize = tester.view.physicalSize / tester.view.devicePixelRatio;
      // Dock sits in the bottom half (natural thumb reach zone).
      expect(initialDockRect.top, greaterThan(screenSize.height * 0.5));

      // Scroll body down to Click Points; thumb dock must remain pinned at identical Y.
      await tester.ensureVisible(find.byKey(const Key('add_point_button')));
      await tester.pumpAndSettle();
      final afterScrollDockRect = tester.getRect(dockFinder);
      expect(afterScrollDockRect.top, equals(initialDockRect.top));
      expect(find.byKey(const Key('primary_action_button')), findsOneWidget);
    });

    testWidgets('honors reduced motion (disableAnimations: true) cleanly while running', (
      WidgetTester tester,
    ) async {
      final bridge = FakeNativeBridgeClient(accessibilityGranted: true, overlayGranted: true);
      final vm = ClickerViewModel(bridge: bridge, storage: SettingsStorage());
      addTearDown(() async {
        vm.dispose();
        await bridge.close();
      });

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: AutoClickApp(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('primary_action_button')));
      await tester.pump();
      expect(find.text('Running'), findsOneWidget);

      await tester.tap(find.byKey(const Key('stop_button')));
      await tester.pumpAndSettle();
      expect(find.text('Stopped'), findsOneWidget);
    });
  });
}
