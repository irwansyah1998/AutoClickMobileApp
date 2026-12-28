import 'dart:async';

import 'package:autoclickmobileapp/core/constants/app_constants.dart';
import 'package:autoclickmobileapp/core/theme/colors.dart';
import 'package:autoclickmobileapp/core/theme/dimensions.dart';
import 'package:autoclickmobileapp/core/theme/typography.dart';
import 'package:autoclickmobileapp/core/utils/validators.dart';
import 'package:autoclickmobileapp/data/models/click_configuration.dart';
import 'package:autoclickmobileapp/data/models/click_point.dart';
import 'package:autoclickmobileapp/features/clicker/domain/clicker_status.dart';
import 'package:autoclickmobileapp/features/clicker/presentation/clicker_view_model.dart';
import 'package:flutter/material.dart';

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

  Color _statusColor(ClickerStatus status) {
    switch (status) {
      case ClickerStatus.idle:
        return AppColors.primary;
      case ClickerStatus.running:
        return AppColors.success;
      case ClickerStatus.paused:
        return AppColors.warning;
      case ClickerStatus.stopped:
        return AppColors.textSecondary;
      case ClickerStatus.error:
        return AppColors.error;
    }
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
          backgroundColor: AppColors.surface,
          title: const Text('Reset Configuration?'),
          content: const Text(
            'This replaces your current timing, loop settings, and all saved click points with defaults.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_reset_button'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.of(dialogContext).pop(true),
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
    return AnimatedBuilder(
      animation: _viewModel,
      builder: (context, _) {
        final statusColor = _statusColor(_viewModel.status);
        final primaryButtonLabel = _viewModel.isPaused ? 'RESUME' : 'START';

        return Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppDimensions.paddingLarge),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          AppConstants.appName,
                          style: AppTypography.title.copyWith(color: AppColors.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        key: const Key('status_badge'),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, size: 8, color: statusColor),
                            const SizedBox(width: 6),
                            Text(
                              _viewModel.statusLabel(),
                              style: AppTypography.caption.copyWith(color: statusColor),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_viewModel.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    _buildBanner(
                      key: const Key('error_banner'),
                      color: AppColors.error,
                      icon: Icons.error_outline,
                      message: _viewModel.errorMessage!,
                      onDismiss: _viewModel.clearError,
                    ),
                  ],
                  if (_viewModel.infoMessage != null) ...[
                    const SizedBox(height: 12),
                    _buildBanner(
                      key: const Key('info_banner'),
                      color: AppColors.primary,
                      icon: Icons.info_outline,
                      message: _viewModel.infoMessage!,
                      onDismiss: _viewModel.clearInfo,
                    ),
                  ],
                  if (_viewModel.isUltraFastInterval) ...[
                    const SizedBox(height: 12),
                    _buildBanner(
                      key: const Key('fast_interval_warning'),
                      color: AppColors.warning,
                      icon: Icons.warning_amber_rounded,
                      message:
                          'Interval below ${AppConstants.recommendedMinIntervalMs} ms may make touch controls harder to interrupt. Native dispatch clamps cadence safely.',
                    ),
                  ],
                  const SizedBox(height: 16),
                  _buildPermissionsCard(),
                  const SizedBox(height: 16),
                  _buildFloatingOverlayCard(),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      key: const Key('primary_action_button'),
                      onPressed: (_viewModel.isRunning || _viewModel.isBusy)
                          ? null
                          : () => unawaited(_viewModel.start()),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryStrong,
                        foregroundColor: AppColors.background,
                      ),
                      child: Text(primaryButtonLabel),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('pause_button'),
                          onPressed: (_viewModel.isRunning && !_viewModel.isBusy)
                              ? () => unawaited(_viewModel.pause())
                              : null,
                          child: const Text('PAUSE'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('stop_button'),
                          onPressed: (_viewModel.isSessionActive && !_viewModel.isBusy)
                              ? () => unawaited(_viewModel.stop())
                              : null,
                          child: const Text('STOP'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildMetricCard(),
                  const SizedBox(height: 16),
                  _buildConfigPanel(),
                  const SizedBox(height: 16),
                  _buildPointsPanel(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBanner({
    required Key key,
    required Color color,
    required IconData icon,
    required String message,
    VoidCallback? onDismiss,
  }) {
    return Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.paddingMedium),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.caption.copyWith(color: AppColors.textPrimary),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: const Icon(Icons.close, size: 16, color: AppColors.textSecondary),
              tooltip: 'Dismiss',
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }

  Widget _buildPermissionsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.paddingLarge),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                icon: const Icon(Icons.refresh, color: AppColors.textSecondary),
                onPressed: () => unawaited(_viewModel.refreshPermissions()),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _permissionRow(
            label: 'Accessibility Service',
            granted: _viewModel.accessibilityGranted,
            requiredBadge: true,
            actionKey: const Key('enable_accessibility_button'),
            onAction: () => unawaited(_viewModel.openAccessibilitySettings()),
          ),
          const Divider(color: AppColors.divider, height: 20),
          _permissionRow(
            label: 'Display Over Apps',
            granted: _viewModel.overlayGranted,
            requiredBadge: false,
            ungrantedLabel: 'Required for Floating',
            actionKey: const Key('enable_overlay_button'),
            onAction: () => unawaited(_viewModel.openOverlaySettings()),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingOverlayCard() {
    final badgeColor = _viewModel.pickerActive
        ? AppColors.warning
        : (_viewModel.overlayVisible ? AppColors.success : AppColors.textSecondary);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.paddingLarge),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Floating Overlay',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading.copyWith(color: AppColors.textPrimary),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: const Key('overlay_status_badge'),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _viewModel.overlayStatusLabel(),
                  style: AppTypography.caption.copyWith(color: badgeColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Float a draggable Play/Pause/Stop dock, numbered touch-through target markers, and a crosshair coordinate picker over any app.',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  key: const Key('toggle_overlay_button'),
                  onPressed: _viewModel.isBusy
                      ? null
                      : () => unawaited(_viewModel.toggleOverlay()),
                  child: Text(
                    _viewModel.overlayVisible ? 'Hide Floating Bar' : 'Show Floating Bar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  key: const Key('pick_point_button'),
                  onPressed: (_viewModel.isBusy || _viewModel.isSessionActive)
                      ? null
                      : () => unawaited(
                            _viewModel.pickerActive
                                ? _viewModel.cancelPointPicker()
                                : _viewModel.startPointPicker(),
                          ),
                  child: Text(
                    _viewModel.pickerActive ? 'Cancel Picker' : 'Pick Point',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _permissionRow({
    required String label,
    required bool granted,
    required bool requiredBadge,
    String? ungrantedLabel,
    required Key actionKey,
    required VoidCallback onAction,
  }) {
    final badgeColor = granted
        ? AppColors.success
        : (requiredBadge ? AppColors.error : AppColors.warning);
    final statusText = granted
        ? 'Granted'
        : (ungrantedLabel ?? (requiredBadge ? 'Required' : 'Optional'));

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTypography.body.copyWith(color: AppColors.textPrimary)),
              const SizedBox(height: 2),
              Text(statusText, style: AppTypography.caption.copyWith(color: badgeColor)),
            ],
          ),
        ),
        TextButton(
          key: actionKey,
          onPressed: onAction,
          child: Text(granted ? 'Settings' : 'Enable'),
        ),
      ],
    );
  }

  Widget _buildMetricCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.paddingLarge),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _metricItem(
                  'Clicks',
                  '${_viewModel.clickCount}',
                  valueKey: const Key('clicks_metric'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metricItem(
                  'Elapsed',
                  _viewModel.formatElapsed(),
                  valueKey: const Key('elapsed_metric'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: AppColors.divider),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _metricItem(
                  'Current Point',
                  _viewModel.currentPointDisplay(),
                  valueColor: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metricItem(
                  'Loops',
                  _viewModel.loopProgressDisplay(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricItem(
    String title,
    String value, {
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
        const SizedBox(height: 6),
        Text(
          value,
          key: valueKey,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.heading.copyWith(color: valueColor),
        ),
      ],
    );
  }

  Widget _buildConfigPanel() {
    final config = _viewModel.configuration;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.paddingLarge),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _viewModel.isSessionActive ? null : _confirmResetDefaults,
                    child: const Text('Reset'),
                  ),
                  TextButton(
                    key: const Key('edit_config_button'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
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
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Stop session to edit timing or click points.',
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
              ),
            ),
          _infoRow('Click Interval', '${config.intervalMs} ms'),
          _infoRow('Point Delay', '${config.pointDelayMs} ms'),
          _infoRow('Delay Mode', config.useCustomDelay ? 'Per-Point Custom' : 'Uniform'),
          _infoRow('Loop', config.infiniteLoop ? 'Unlimited' : '${config.loopCount}'),
          _infoRow(
            'Active Points',
            '${config.enabledPoints.length} enabled / ${config.points.length} total',
          ),
        ],
      ),
    );
  }

  Widget _buildPointsPanel() {
    final points = _viewModel.configuration.points;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.paddingLarge),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _viewModel.isSessionActive ? null : () => _showPointDialog(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Point'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < points.length; i++) ...[
            if (i > 0) const Divider(color: AppColors.divider, height: 16),
            _pointRow(points[i], canDelete: points.length > 1),
          ],
        ],
      ),
    );
  }

  Widget _pointRow(ClickPoint point, {required bool canDelete}) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                point.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body.copyWith(
                  color: point.enabled ? AppColors.textPrimary : AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '(${point.x}, ${point.y}) · delay ${point.delayMs} ms',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        Switch(
          value: point.enabled,
          onChanged: _viewModel.isSessionActive
              ? null
              : (val) => unawaited(_viewModel.togglePoint(point.id, val)),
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
            Icons.delete_outline,
            size: 18,
            color: (canDelete && !_viewModel.isSessionActive)
                ? AppColors.error
                : AppColors.divider,
          ),
          onPressed: (canDelete && !_viewModel.isSessionActive)
              ? () => unawaited(_viewModel.removePoint(point.id))
              : null,
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body.copyWith(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: AppTypography.body.copyWith(color: AppColors.textPrimary),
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
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Edit Configuration'),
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
            const SizedBox(height: 12),
            TextField(
              key: const Key('point_delay_field'),
              controller: _delayController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Default Point Delay (ms)',
                helperText: '0 – 60000 ms',
              ),
            ),
            const SizedBox(height: 12),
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
              const SizedBox(height: 8),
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
              const SizedBox(height: 10),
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
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(existing == null ? 'Add Click Point' : 'Edit Click Point'),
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
            const SizedBox(height: 12),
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
                const SizedBox(width: 12),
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
            const SizedBox(height: 12),
            TextField(
              key: const Key('point_item_delay_field'),
              controller: _delayController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Point Delay (ms)',
                helperText: '0 – 60000 ms',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enabled'),
              value: _enabled,
              onChanged: (val) => setState(() => _enabled = val),
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 8),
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
