import 'dart:async';

import 'package:autoclickmobileapp/core/constants/app_constants.dart';
import 'package:autoclickmobileapp/core/theme/colors.dart';
import 'package:autoclickmobileapp/core/theme/dimensions.dart';
import 'package:autoclickmobileapp/core/theme/typography.dart';
import 'package:autoclickmobileapp/core/utils/validators.dart';
import 'package:autoclickmobileapp/core/widgets/tactile_widgets.dart';
import 'package:autoclickmobileapp/data/models/click_configuration.dart';
import 'package:autoclickmobileapp/data/models/click_point.dart';
import 'package:autoclickmobileapp/features/clicker/domain/clicker_status.dart';
import 'package:autoclickmobileapp/features/clicker/presentation/clicker_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class HomePage extends StatefulWidget {
  final ClickerViewModel? viewModel;

  const HomePage({super.key, this.viewModel});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late final ClickerViewModel _viewModel;
  late final bool _ownsViewModel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsViewModel = widget.viewModel == null;
    _viewModel = widget.viewModel ?? ClickerViewModel();
    unawaited(_viewModel.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_viewModel.syncWithNative());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsViewModel) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  SemanticTone _statusTone(ClickerStatus status) {
    switch (status) {
      case ClickerStatus.idle:
        return AppColors.primaryTone;
      case ClickerStatus.running:
        return AppColors.successTone;
      case ClickerStatus.paused:
        return AppColors.warningTone;
      case ClickerStatus.stopped:
        return AppColors.neutralTone;
      case ClickerStatus.error:
        return AppColors.errorTone;
    }
  }

  SemanticTone _overlayTone() {
    if (_viewModel.pickerActive) return AppColors.warningTone;
    if (_viewModel.overlayVisible) return AppColors.successTone;
    return AppColors.neutralTone;
  }

  Future<void> _showEditConfigDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _EditConfigDialog(viewModel: _viewModel),
    );
  }

  Future<void> _showPointDialog({ClickPoint? existing}) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _EditPointDialog(viewModel: _viewModel, existing: existing),
    );
  }

  Future<void> _confirmResetDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            side: const BorderSide(color: AppColors.border),
          ),
          title: Text(
            'Reset Configuration?',
            style: AppTypography.heading.copyWith(color: AppColors.textPrimary),
          ),
          content: Text(
            'This replaces your current timing, loop settings, and all saved click points with defaults.',
            style: AppTypography.body.copyWith(color: AppColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_reset_button'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: AppColors.onPrimary,
              ),
              onPressed: () {
                HapticFeedback.mediumImpact();
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Reset'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await _viewModel.resetToDefaults();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final motionDuration = reduceMotion ? AppMotion.instant : AppMotion.normal;

    return AnimatedBuilder(
      animation: _viewModel,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.canvas,
          body: SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  if (_viewModel.errorMessage != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _buildBanner(
                      key: const Key('error_banner'),
                      tone: AppColors.errorTone,
                      icon: Icons.error_outline_rounded,
                      message: _viewModel.errorMessage!,
                      onDismiss: _viewModel.clearError,
                    ),
                  ],
                  if (_viewModel.infoMessage != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _buildBanner(
                      key: const Key('info_banner'),
                      tone: AppColors.infoTone,
                      icon: Icons.info_outline_rounded,
                      message: _viewModel.infoMessage!,
                      onDismiss: _viewModel.clearInfo,
                    ),
                  ],
                  if (_viewModel.isUltraFastInterval) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _buildBanner(
                      key: const Key('fast_interval_warning'),
                      tone: AppColors.warningTone,
                      icon: Icons.warning_amber_rounded,
                      message:
                          'Interval below ${AppConstants.recommendedMinIntervalMs} ms may make touch controls harder to interrupt. Native dispatch clamps cadence safely.',
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  _buildHeroMetricCard(motionDuration),
                  const SizedBox(height: AppSpacing.md),
                  _buildFloatingOverlayCard(),
                  const SizedBox(height: AppSpacing.md),
                  _buildPermissionsCard(),
                  const SizedBox(height: AppSpacing.md),
                  _buildConfigPanel(),
                  const SizedBox(height: AppSpacing.md),
                  _buildPointsPanel(motionDuration),
                ],
              ),
            ),
          ),
          bottomNavigationBar: _buildThumbZoneDock(motionDuration),
        );
      },
    );
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppConstants.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.title.copyWith(color: AppColors.textPrimary),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Android Gesture Automation',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        SemanticStatusPill(
          key: const Key('status_badge'),
          tone: _statusTone(_viewModel.status),
          label: _viewModel.statusLabel(),
          pulsing: _viewModel.isRunning,
        ),
      ],
    );
  }

  Widget _buildThumbZoneDock(Duration motionDuration) {
    final primaryLabel = _viewModel.isPaused ? 'RESUME' : 'START';
    final primaryIcon = _viewModel.isPaused
        ? Icons.play_circle_outline_rounded
        : Icons.play_arrow_rounded;
    final canPrimary = !_viewModel.isRunning && !_viewModel.isBusy;
    final canPause = _viewModel.isRunning && !_viewModel.isBusy;
    final canStop = _viewModel.isSessionActive && !_viewModel.isBusy;

    return Container(
      key: const Key('thumb_zone_dock'),
      decoration: const BoxDecoration(
        color: AppColors.surfaceElevated,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TactilePress(
                enabled: canPrimary,
                heavyHaptic: true,
                child: SizedBox(
                  width: double.infinity,
                  height: AppTouchTargets.primaryButtonHeight,
                  child: FilledButton.icon(
                    key: const Key('primary_action_button'),
                    onPressed: canPrimary ? () => unawaited(_viewModel.start()) : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryStrong,
                      foregroundColor: AppColors.onPrimary,
                      disabledBackgroundColor: AppColors.surfaceSubtle,
                      disabledForegroundColor: AppColors.textMuted,
                    ),
                    icon: Icon(primaryIcon, size: 22),
                    label: AnimatedSwitcher(
                      duration: motionDuration,
                      child: Text(
                        primaryLabel,
                        key: ValueKey<String>(primaryLabel),
                        style: AppTypography.label.copyWith(
                          fontSize: 15,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: TactilePress(
                      enabled: canPause,
                      child: SizedBox(
                        height: AppTouchTargets.secondaryButtonHeight,
                        child: OutlinedButton.icon(
                          key: const Key('pause_button'),
                          onPressed: canPause ? () => unawaited(_viewModel.pause()) : null,
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                canPause ? AppColors.warning : AppColors.textMuted,
                            backgroundColor:
                                canPause ? AppColors.warningSurface : Colors.transparent,
                            side: BorderSide(
                              color: canPause ? AppColors.warningBorder : AppColors.border,
                            ),
                          ),
                          icon: const Icon(Icons.pause_rounded, size: 18),
                          label: const Text(
                            'PAUSE',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TactilePress(
                      enabled: canStop,
                      heavyHaptic: true,
                      child: SizedBox(
                        height: AppTouchTargets.secondaryButtonHeight,
                        child: OutlinedButton.icon(
                          key: const Key('stop_button'),
                          onPressed: canStop ? () => unawaited(_viewModel.stop()) : null,
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                canStop ? AppColors.error : AppColors.textMuted,
                            backgroundColor:
                                canStop ? AppColors.errorSurface : Colors.transparent,
                            side: BorderSide(
                              color: canStop ? AppColors.errorBorder : AppColors.border,
                            ),
                          ),
                          icon: const Icon(Icons.stop_rounded, size: 18),
                          label: const Text(
                            'STOP',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBanner({
    required Key key,
    required SemanticTone tone,
    required IconData icon,
    required String message,
    VoidCallback? onDismiss,
  }) {
    return Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: tone.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: tone.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: tone.foreground, size: 18),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: AppTypography.caption.copyWith(color: AppColors.textPrimary),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.textSecondary),
              tooltip: 'Dismiss',
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }

  Widget _surfaceCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  Widget _buildHeroMetricCard(Duration motionDuration) {
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _heroMetricItem(
                  title: 'Clicks',
                  value: '${_viewModel.clickCount}',
                  valueKey: const Key('clicks_metric'),
                  motionDuration: motionDuration,
                  valueColor: _viewModel.isRunning
                      ? AppColors.success
                      : AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _heroMetricItem(
                  title: 'Elapsed',
                  value: _viewModel.formatElapsed(),
                  valueKey: const Key('elapsed_metric'),
                  motionDuration: motionDuration,
                ),
              ),
            ],
          ),
          const Divider(color: AppColors.divider, height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _secondaryMetricItem(
                  title: 'Current Point',
                  value: _viewModel.currentPointDisplay(),
                  valueColor: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _secondaryMetricItem(
                  title: 'Loops',
                  value: _viewModel.loopProgressDisplay(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroMetricItem({
    required String title,
    required String value,
    required Duration motionDuration,
    Color valueColor = AppColors.textPrimary,
    Key? valueKey,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xxs),
        AnimatedSwitcher(
          duration: motionDuration,
          child: Text(
            value,
            key: valueKey ?? ValueKey<String>('$title:$value'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.metric.copyWith(color: valueColor),
          ),
        ),
      ],
    );
  }

  Widget _secondaryMetricItem({
    required String title,
    required String value,
    Color valueColor = AppColors.textPrimary,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.subheading.copyWith(
            color: valueColor,
            fontFeatures: AppTypography.metric.fontFeatures,
          ),
        ),
      ],
    );
  }

  Widget _buildFloatingOverlayCard() {
    final canPick = !_viewModel.isBusy && !_viewModel.isSessionActive;
    final canToggle = !_viewModel.isBusy;

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Floating Overlay',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading.copyWith(color: AppColors.textPrimary),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              SemanticStatusPill(
                key: const Key('overlay_status_badge'),
                tone: _overlayTone(),
                label: _viewModel.overlayStatusLabel(),
                icon: _viewModel.pickerActive
                    ? Icons.my_location_rounded
                    : (_viewModel.overlayVisible
                        ? Icons.layers_rounded
                        : Icons.layers_clear_outlined),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Float a draggable Play/Pause/Stop dock, touch-through target markers, and crosshair picker over any app.',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: TactilePress(
                  enabled: canToggle,
                  child: FilledButton.tonal(
                    key: const Key('toggle_overlay_button'),
                    onPressed: canToggle ? () => unawaited(_viewModel.toggleOverlay()) : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: _viewModel.overlayVisible
                          ? AppColors.successSurface
                          : AppColors.primarySurface,
                      foregroundColor: _viewModel.overlayVisible
                          ? AppColors.success
                          : AppColors.primary,
                    ),
                    child: Text(
                      _viewModel.overlayVisible ? 'Hide Floating Bar' : 'Show Floating Bar',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TactilePress(
                  enabled: canPick,
                  child: OutlinedButton(
                    key: const Key('pick_point_button'),
                    onPressed: canPick
                        ? () => unawaited(
                              _viewModel.pickerActive
                                  ? _viewModel.cancelPointPicker()
                                  : _viewModel.startPointPicker(),
                            )
                        : null,
                    child: Text(
                      _viewModel.pickerActive ? 'Cancel Picker' : 'Pick Point',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsCard() {
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Android Permissions',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading.copyWith(color: AppColors.textPrimary),
                ),
              ),
              IconButton(
                key: const Key('refresh_permissions_button'),
                tooltip: 'Refresh permissions',
                icon: const Icon(Icons.refresh_rounded, color: AppColors.textSecondary),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  unawaited(_viewModel.syncWithNative());
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _permissionRow(
            label: 'Accessibility Service',
            granted: _viewModel.accessibilityGranted,
            ungrantedTone: AppColors.errorTone,
            ungrantedLabel: 'Required',
            actionKey: const Key('enable_accessibility_button'),
            onAction: () => unawaited(_viewModel.openAccessibilitySettings()),
          ),
          const Divider(color: AppColors.divider, height: AppSpacing.md),
          _permissionRow(
            label: 'Display Over Apps',
            granted: _viewModel.overlayGranted,
            ungrantedTone: AppColors.warningTone,
            ungrantedLabel: 'Required for Floating',
            actionKey: const Key('enable_overlay_button'),
            onAction: () => unawaited(_viewModel.openOverlaySettings()),
          ),
        ],
      ),
    );
  }

  Widget _permissionRow({
    required String label,
    required bool granted,
    required SemanticTone ungrantedTone,
    required String ungrantedLabel,
    required Key actionKey,
    required VoidCallback onAction,
  }) {
    final tone = granted ? AppColors.successTone : ungrantedTone;
    final statusIcon = granted
        ? Icons.check_circle_outline_rounded
        : Icons.error_outline_rounded;
    final statusText = granted ? 'Granted' : ungrantedLabel;

    return Row(
      children: [
        Icon(statusIcon, size: 18, color: tone.foreground),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body.copyWith(color: AppColors.textPrimary),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                statusText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(color: tone.foreground),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        TextButton(
          key: actionKey,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          ),
          onPressed: onAction,
          child: Text(granted ? 'Settings' : 'Enable'),
        ),
      ],
    );
  }

  Widget _buildConfigPanel() {
    final config = _viewModel.configuration;
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Configuration',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading.copyWith(color: AppColors.textPrimary),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    key: const Key('reset_config_button'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    ),
                    onPressed: _viewModel.isSessionActive ? null : _confirmResetDefaults,
                    child: const Text('Reset'),
                  ),
                  TextButton(
                    key: const Key('edit_config_button'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    ),
                    onPressed: _viewModel.isSessionActive ? null : _showEditConfigDialog,
                    child: const Text('Edit'),
                  ),
                ],
              ),
            ],
          ),
          if (_viewModel.isSessionActive)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(
                'Stop session to edit timing or click points.',
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
              ),
            ),
          _infoRow('Click Interval', '${config.intervalMs} ms', mono: true),
          _infoRow('Point Delay', '${config.pointDelayMs} ms', mono: true),
          _infoRow('Delay Mode', config.useCustomDelay ? 'Per-Point Custom' : 'Uniform'),
          _infoRow(
            'Loop',
            config.infiniteLoop ? 'Unlimited' : '${config.loopCount}',
            mono: !config.infiniteLoop,
          ),
          _infoRow(
            'Active Points',
            '${config.enabledPoints.length} enabled / ${config.points.length} total',
          ),
        ],
      ),
    );
  }

  Widget _buildPointsPanel(Duration motionDuration) {
    final points = _viewModel.configuration.points;
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Click Points',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading.copyWith(color: AppColors.textPrimary),
                ),
              ),
              TextButton.icon(
                key: const Key('add_point_button'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                ),
                onPressed: _viewModel.isSessionActive ? null : () => _showPointDialog(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Point'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          for (var i = 0; i < points.length; i++) ...[
            if (i > 0) const Divider(color: AppColors.divider, height: AppSpacing.md),
            _pointRow(
              points[i],
              orderNumber: i + 1,
              canDelete: points.length > 1,
              motionDuration: motionDuration,
            ),
          ],
        ],
      ),
    );
  }

  Widget _pointRow(
    ClickPoint point, {
    required int orderNumber,
    required bool canDelete,
    required Duration motionDuration,
  }) {
    final indexTone = point.enabled ? AppColors.primaryTone : AppColors.neutralTone;

    return AnimatedOpacity(
      duration: motionDuration,
      opacity: point.enabled ? 1.0 : 0.6,
      child: Row(
        children: [
          Container(
            width: AppSpacing.lg,
            height: AppSpacing.lg,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: indexTone.surface,
              shape: BoxShape.circle,
              border: Border.all(color: indexTone.border),
            ),
            child: Text(
              '$orderNumber',
              style: AppTypography.mono.copyWith(
                color: indexTone.foreground,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  point.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.subheading.copyWith(color: AppColors.textPrimary),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  '(${point.x}, ${point.y}) · delay ${point.delayMs} ms',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          Switch(
            value: point.enabled,
            onChanged: _viewModel.isSessionActive
                ? null
                : (val) {
                    HapticFeedback.selectionClick();
                    unawaited(_viewModel.togglePoint(point.id, val));
                  },
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Edit ${point.label}',
            icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
            onPressed: _viewModel.isSessionActive
                ? null
                : () => _showPointDialog(existing: point),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Delete ${point.label}',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: (canDelete && !_viewModel.isSessionActive)
                  ? AppColors.error
                  : AppColors.textMuted,
            ),
            onPressed: (canDelete && !_viewModel.isSessionActive)
                ? () {
                    HapticFeedback.lightImpact();
                    unawaited(_viewModel.removePoint(point.id));
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool mono = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body.copyWith(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: (mono ? AppTypography.mono : AppTypography.body).copyWith(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditConfigDialog extends StatefulWidget {
  final ClickerViewModel viewModel;

  const _EditConfigDialog({required this.viewModel});

  @override
  State<_EditConfigDialog> createState() => _EditConfigDialogState();
}

class _EditConfigDialogState extends State<_EditConfigDialog> {
  late final TextEditingController _intervalController;
  late final TextEditingController _delayController;
  late final TextEditingController _loopCountController;
  late LoopMode _loopMode;
  late bool _useCustomDelay;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final config = widget.viewModel.configuration;
    _intervalController = TextEditingController(text: '${config.intervalMs}');
    _delayController = TextEditingController(text: '${config.pointDelayMs}');
    _loopCountController = TextEditingController(text: '${config.loopCount}');
    _loopMode = config.loopMode;
    _useCustomDelay = config.useCustomDelay;
  }

  @override
  void dispose() {
    _intervalController.dispose();
    _delayController.dispose();
    _loopCountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final config = widget.viewModel.configuration;
    final interval = AppValidators.parseIntInRange(
      _intervalController.text,
      AppConstants.minIntervalMs,
      AppConstants.maxIntervalMs,
    );
    final delay = AppValidators.parseIntInRange(
      _delayController.text,
      AppConstants.minPointDelayMs,
      AppConstants.maxPointDelayMs,
    );
    final loops = _loopMode == LoopMode.finite
        ? AppValidators.parseIntInRange(
            _loopCountController.text,
            AppConstants.minLoopCount,
            AppConstants.maxCustomLoopCount,
          )
        : config.loopCount;

    if (interval == null) {
      setState(() => _validationError = 'Interval must be between 1 and 60000 ms.');
      return;
    }
    if (delay == null) {
      setState(() => _validationError = 'Point delay must be between 0 and 60000 ms.');
      return;
    }
    if (loops == null) {
      setState(() => _validationError = 'Loop count must be between 1 and 100000.');
      return;
    }

    final saved = await widget.viewModel.updateSettings(
      intervalMs: interval,
      pointDelayMs: delay,
      useCustomDelay: _useCustomDelay,
      loopMode: _loopMode,
      loopCount: loops,
    );
    if (saved && mounted) {
      HapticFeedback.lightImpact();
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        side: const BorderSide(color: AppColors.border),
      ),
      title: Text(
        'Edit Configuration',
        style: AppTypography.heading.copyWith(color: AppColors.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('interval_field'),
              controller: _intervalController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Click Interval (ms)',
                helperText: '1 – 60000 ms (recommended >= 50 ms)',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const Key('point_delay_field'),
              controller: _delayController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Default Point Delay (ms)',
                helperText: '0 – 60000 ms',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use Per-Point Delay'),
              value: _useCustomDelay,
              onChanged: (val) => setState(() => _useCustomDelay = val),
            ),
            SwitchListTile(
              key: const Key('unlimited_loop_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Unlimited Loop'),
              value: _loopMode == LoopMode.unlimited,
              onChanged: (val) => setState(() {
                _loopMode = val ? LoopMode.unlimited : LoopMode.finite;
              }),
            ),
            if (_loopMode == LoopMode.finite) ...[
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: const Key('loop_count_field'),
                controller: _loopCountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Loop Count',
                  helperText: '1 – 100000 loops',
                ),
              ),
            ],
            if (_validationError != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _validationError!,
                style: AppTypography.caption.copyWith(color: AppColors.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_config_button'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EditPointDialog extends StatefulWidget {
  final ClickerViewModel viewModel;
  final ClickPoint? existing;

  const _EditPointDialog({required this.viewModel, this.existing});

  @override
  State<_EditPointDialog> createState() => _EditPointDialogState();
}

class _EditPointDialogState extends State<_EditPointDialog> {
  late final TextEditingController _labelController;
  late final TextEditingController _xController;
  late final TextEditingController _yController;
  late final TextEditingController _delayController;
  late bool _enabled;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final nextNumber = widget.viewModel.configuration.points.length + 1;
    _labelController = TextEditingController(
      text: existing?.label ?? 'Point $nextNumber',
    );
    _xController = TextEditingController(text: '${existing?.x ?? 500}');
    _yController = TextEditingController(text: '${existing?.y ?? 800}');
    _delayController = TextEditingController(
      text: '${existing?.delayMs ?? widget.viewModel.configuration.pointDelayMs}',
    );
    _enabled = existing?.enabled ?? true;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _xController.dispose();
    _yController.dispose();
    _delayController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final x = AppValidators.parseIntInRange(
      _xController.text,
      0,
      AppConstants.maxCoordinate,
    );
    final y = AppValidators.parseIntInRange(
      _yController.text,
      0,
      AppConstants.maxCoordinate,
    );
    final delay = AppValidators.parseIntInRange(
      _delayController.text,
      AppConstants.minPointDelayMs,
      AppConstants.maxPointDelayMs,
    );

    if (x == null || y == null) {
      setState(() {
        _validationError =
            'Coordinates X and Y must be between 0 and ${AppConstants.maxCoordinate}.';
      });
      return;
    }
    if (delay == null) {
      setState(() => _validationError = 'Delay must be between 0 and 60000 ms.');
      return;
    }

    final existing = widget.existing;
    final nextPoint = ClickPoint(
      id: existing?.id,
      label: _labelController.text.trim(),
      x: x,
      y: y,
      delayMs: delay,
      enabled: _enabled,
    );

    final saved = existing == null
        ? await widget.viewModel.addPoint(nextPoint)
        : await widget.viewModel.updatePoint(existing.id, nextPoint);

    if (saved && mounted) {
      HapticFeedback.lightImpact();
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      backgroundColor: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        side: const BorderSide(color: AppColors.border),
      ),
      title: Text(
        existing == null ? 'Add Click Point' : 'Edit Click Point',
        style: AppTypography.heading.copyWith(color: AppColors.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('point_label_field'),
              controller: _labelController,
              decoration: const InputDecoration(labelText: 'Label'),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('point_x_field'),
                    controller: _xController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'X (px)'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    key: const Key('point_y_field'),
                    controller: _yController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Y (px)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const Key('point_item_delay_field'),
              controller: _delayController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Point Delay (ms)',
                helperText: '0 – 60000 ms',
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enabled'),
              value: _enabled,
              onChanged: (val) => setState(() => _enabled = val),
            ),
            if (_validationError != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _validationError!,
                style: AppTypography.caption.copyWith(color: AppColors.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_point_button'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
