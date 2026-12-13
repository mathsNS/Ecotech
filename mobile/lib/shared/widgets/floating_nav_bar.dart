import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'app_motion.dart';

/// Item individual exibido na [FloatingCurvedNavBar].
class FloatingNavItem {
  const FloatingNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
    this.key,
  });

  final Key? key;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;
}

/// Ação circular central elevada (encaixada no recorte côncavo da barra).
class FloatingNavCenterAction {
  const FloatingNavCenterAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge = 0,
    this.selected = false,
    this.showLabel = false,
    this.key,
  });

  final Key? key;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;
  final bool selected;
  final bool showLabel;
}

/// Barra de navegação flutuante em formato pílula com sombra macia,
/// recorte côncavo central orgânico, pill suave no item ativo e rótulos curtos.
class FloatingCurvedNavBar extends StatelessWidget {
  const FloatingCurvedNavBar({
    required this.items,
    this.centerAction,
    super.key,
  });

  final List<FloatingNavItem> items;
  final FloatingNavCenterAction? centerAction;

  static const double _barHeight = 64;
  static const double _barRadius = 26;
  static const double _fabSize = 50;
  static const double _topOverflow = 16;
  static const Color _inactiveColor = Color(0xFF7D8781);

  @override
  Widget build(BuildContext context) {
    final hasCenter = centerAction != null;
    final bottomPadding = math.max(MediaQuery.paddingOf(context).bottom, 14.0);
    final leftCount = hasCenter ? (items.length / 2).floor() : items.length;
    final leftItems = items.take(leftCount).toList();
    final rightItems = hasCenter
        ? items.skip(leftCount).toList()
        : const <FloatingNavItem>[];
    final totalHeight = _barHeight + (hasCenter ? _topOverflow : 0);

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, bottomPadding),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SizedBox(
              height: totalHeight,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: _barHeight,
                    child: CustomPaint(
                      painter: _FloatingBarPainter(
                        hasNotch: hasCenter,
                        radius: _barRadius,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            for (final item in leftItems)
                              _NavIconTile(item: item),
                            if (hasCenter) const SizedBox(width: 72),
                            for (final item in rightItems)
                              _NavIconTile(item: item),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (hasCenter)
                    Positioned(
                      top: 0,
                      child: Tooltip(
                        message: centerAction!.label,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppTapScale(
                              key: centerAction!.key,
                              semanticLabel: centerAction!.label,
                              scale: 0.92,
                              onTap: centerAction!.onTap,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: _fabSize,
                                    height: _fabSize,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: centerAction!.selected
                                            ? const [
                                                AppColors.primaryLight,
                                                AppColors.primary,
                                              ]
                                            : const [
                                                AppColors.gradientStart,
                                                AppColors.primaryDark,
                                              ],
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x421E6A43),
                                          blurRadius: 16,
                                          offset: Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      centerAction!.icon,
                                      size: 24,
                                      color: Colors.white,
                                    ),
                                  ),
                                  if (centerAction!.badge > 0)
                                    Positioned(
                                      top: -3,
                                      right: -3,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        constraints: const BoxConstraints(
                                          minWidth: 20,
                                          minHeight: 20,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.error,
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 1.8,
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            '${centerAction!.badge}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              height: 1.1,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (centerAction!.showLabel) ...[
                              const SizedBox(height: 5),
                              SizedBox(
                                width: 70,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    centerAction!.label,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 10,
                                      height: 1.0,
                                      fontWeight: centerAction!.selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: centerAction!.selected
                                          ? AppColors.primary
                                          : _inactiveColor,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavIconTile extends StatelessWidget {
  const _NavIconTile({required this.item});

  final FloatingNavItem item;

  @override
  Widget build(BuildContext context) {
    final activeColor = item.selected
        ? AppColors.primary
        : FloatingCurvedNavBar._inactiveColor;
    return Expanded(
      child: Tooltip(
        message: item.label,
        child: Semantics(
          button: true,
          selected: item.selected,
          label: item.label,
          child: AppTapScale(
            key: item.key,
            onTap: item.onTap,
            scale: 0.93,
            child: SizedBox(
              height: FloatingCurvedNavBar._barHeight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: item.selected ? 46 : 36,
                    height: 30,
                    decoration: BoxDecoration(
                      color: item.selected
                          ? AppColors.secondary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Center(
                      child: Badge.count(
                        count: item.badge,
                        isLabelVisible: item.badge > 0,
                        offset: const Offset(6, -5),
                        backgroundColor: AppColors.primary,
                        textStyle: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                        child: Icon(item.icon, size: 20, color: activeColor),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.1,
                      letterSpacing: -0.1,
                      color: activeColor,
                      fontWeight: item.selected
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingBarPainter extends CustomPainter {
  const _FloatingBarPainter({required this.hasNotch, required this.radius});

  final bool hasNotch;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildPath(size);

    // Sombra ampla e macia com tint esmeralda sutil.
    final outerShadow = Paint()
      ..color = const Color(0x1C154B2D)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);
    canvas.save();
    canvas.translate(0, 8);
    canvas.drawPath(path, outerShadow);
    canvas.restore();

    final contactShadow = Paint()
      ..color = const Color(0x0E154B2D)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.save();
    canvas.translate(0, 2);
    canvas.drawPath(path, contactShadow);
    canvas.restore();

    final fill = Paint()
      ..color = AppColors.background
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fill);
  }

  Path _buildPath(Size size) {
    final w = size.width;
    final h = size.height;
    final r = math.min(radius, h / 2);

    if (!hasNotch) {
      return Path()..addRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), Radius.circular(r)),
      );
    }

    final cx = w / 2;
    const halfSpan = 50.0;
    const depth = 36.0;

    return Path()
      ..moveTo(r, 0)
      ..lineTo(cx - halfSpan, 0)
      ..cubicTo(cx - 35, 0, cx - 31, depth, cx, depth)
      ..cubicTo(cx + 31, depth, cx + 35, 0, cx + halfSpan, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: Radius.circular(r))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: Radius.circular(r))
      ..lineTo(0, r)
      ..arcToPoint(Offset(r, 0), radius: Radius.circular(r))
      ..close();
  }

  @override
  bool shouldRepaint(covariant _FloatingBarPainter oldDelegate) =>
      oldDelegate.hasNotch != hasNotch || oldDelegate.radius != radius;
}
