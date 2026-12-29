import 'package:autoclickmobileapp/core/theme/colors.dart';
import 'package:autoclickmobileapp/core/theme/dimensions.dart';
import 'package:autoclickmobileapp/core/theme/typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Adds subtle tactile press scale and optional haptic feedback while honoring
/// [MediaQueryData.disableAnimations].
class TactilePress extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final bool heavyHaptic;

  const TactilePress({
    super.key,
    required this.child,
    this.enabled = true,
    this.heavyHaptic = false,
  });

  @override
  State<TactilePress> createState() => _TactilePressState();
}

class _TactilePressState extends State<TactilePress> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    if (value) {
      if (widget.heavyHaptic) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    }
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final targetScale = (_pressed && widget.enabled && !reduceMotion)
        ? AppMotion.pressScale
        : 1.0;

    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: targetScale,
        duration: reduceMotion ? AppMotion.instant : AppMotion.fast,
        curve: AppMotion.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Live activity dot that pulses gently ONLY while [isActive] is true and reduced
/// motion is disabled, preventing unnecessary ticker work when idle.
class PulsingStatusDot extends StatefulWidget {
  final Color color;
  final bool isActive;
  final double size;

  const PulsingStatusDot({
    super.key,
    required this.color,
    required this.isActive,
    this.size = 8,
  });

  @override
  State<PulsingStatusDot> createState() => _PulsingStatusDotState();
}

class _PulsingStatusDotState extends State<PulsingStatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.pulse,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant PulsingStatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.isActive && !reduceMotion) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!widget.isActive || reduceMotion) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: 0.45 + (0.55 * t)),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.45 * t),
                blurRadius: 6 * t,
                spreadRadius: 1.5 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Semantic status pill pairing icon/dot + explicit text + tinted container + border
/// with smooth reduced-motion-safe transitions.
class SemanticStatusPill extends StatelessWidget {
  final SemanticTone tone;
  final String label;
  final bool pulsing;
  final IconData? icon;

  const SemanticStatusPill({
    super.key,
    required this.tone,
    required this.label,
    this.pulsing = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final duration = reduceMotion ? AppMotion.instant : AppMotion.normal;

    return AnimatedContainer(
      duration: duration,
      curve: AppMotion.easeOut,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tone.surface,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: tone.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: 12, color: tone.foreground)
          else
            PulsingStatusDot(color: tone.foreground, isActive: pulsing),
          const SizedBox(width: AppSpacing.xs),
          AnimatedSwitcher(
            duration: duration,
            child: Text(
              label,
              key: ValueKey<String>(label),
              style: AppTypography.caption.copyWith(
                color: tone.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
