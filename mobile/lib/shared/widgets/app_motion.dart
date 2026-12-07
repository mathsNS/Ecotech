import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// Feedback tátil sutil (escala 0.97 + háptico) no lugar do ripple circular do Material.
class AppTapScale extends StatefulWidget {
  const AppTapScale({
    required this.child,
    required this.onTap,
    this.scale = 0.97,
    this.enableHaptics = true,
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool enableHaptics;
  final String? semanticLabel;

  @override
  State<AppTapScale> createState() => _AppTapScaleState();
}

class _AppTapScaleState extends State<AppTapScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      onTap: enabled
          ? () {
              if (widget.enableHaptics) {
                HapticFeedback.selectionClick();
              }
              widget.onTap?.call();
            }
          : null,
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _pressed ? 0.88 : 1.0,
          duration: const Duration(milliseconds: 110),
          child: widget.child,
        ),
      ),
    );
    if (widget.semanticLabel == null) return content;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: content,
    );
  }
}

/// Selo canônico de Tier usado no Dashboard e no Perfil (mesma cor em todo o app).
class TierBadgePill extends StatelessWidget {
  const TierBadgePill({
    required this.tier,
    this.showPrefix = false,
    super.key,
  });

  final String tier;
  final bool showPrefix;

  @override
  Widget build(BuildContext context) {
    final style = AppColors.tierStyle(tier);
    final label = showPrefix ? 'Tier $tier' : tier.toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppShadows.subtle,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.award, size: 14, color: style.foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: showPrefix ? 0 : 0.4,
              color: style.foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bloco de carregamento estilo Skeleton Shimmer (substitui spinners girando).
class AppSkeletonBox extends StatefulWidget {
  const AppSkeletonBox({
    required this.height,
    this.width = double.infinity,
    this.radius = 16,
    super.key,
  });

  final double height;
  final double width;
  final double radius;

  @override
  State<AppSkeletonBox> createState() => _AppSkeletonBoxState();
}

class _AppSkeletonBoxState extends State<AppSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        color: Color.lerp(
          const Color(0xFFE7ECE8),
          const Color(0xFFF0F4F1),
          _controller.value,
        ),
      ),
    ),
  );
}

/// Skeleton dedicado para carregamento suave do Dashboard (sem flash de navbar antiga).
class AppDashboardSkeleton extends StatelessWidget {
  const AppDashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeletonBox(width: 140, height: 14, radius: 8),
              SizedBox(height: 10),
              AppSkeletonBox(width: 210, height: 30, radius: 10),
              SizedBox(height: 24),
              AppSkeletonBox(height: 176, radius: 24),
              SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AppSkeletonBox(width: 72, height: 76, radius: 18),
                  AppSkeletonBox(width: 72, height: 76, radius: 18),
                  AppSkeletonBox(width: 72, height: 76, radius: 18),
                  AppSkeletonBox(width: 72, height: 76, radius: 18),
                ],
              ),
              SizedBox(height: 22),
              AppSkeletonBox(height: 196, radius: 24),
              SizedBox(height: 24),
              AppSkeletonBox(width: 170, height: 20, radius: 8),
              SizedBox(height: 14),
              AppSkeletonBox(height: 58, radius: 12),
              SizedBox(height: 10),
              AppSkeletonBox(height: 58, radius: 12),
            ],
          ),
        ),
      ),
    ],
  );
}
